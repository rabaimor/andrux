//! After the start: the program's stops and its end told to the stand-in, the
//! caller's signals handed to it, until one of the two is gone. This process
//! leads the program's session, so that the program's group is one a key can
//! stop: the kernel drops Ctrl+Z for a group with nothing above it.
use crate::sys::event::{self, Signals, IN, SIGCONT, SIGHUP, SIGINT, SIGQUIT, SIGTERM, SIGTSTP};
use crate::sys::{self, pid_t, tty};
use std::io::{Read, Write};
use std::os::fd::{AsRawFd, OwnedFd};
use std::os::unix::net::UnixStream;

pub struct Watch {
    pub c: UnixStream,
    /// SIGCHLD, held since before the start.
    pub ends: Signals,
    pub p: pid_t,
    pub tty: Option<OwnedFd>,
}

impl Watch {
    pub fn run(mut self) {
        let mut heard: Vec<u8> = vec![];
        loop {
            let got = event::wait_for([(self.ends.fd(), IN), (self.c.as_raw_fd(), IN)]);
            while self.ends.next().is_some() {}
            // WNOHANG and WUNTRACED: its ends and its stops
            while let Ok((q, st)) = sys::wait(self.p, 1 | 2) {
                if q != self.p { break; }
                if st & 0xff != 0x7f { return self.ended(st); }
                // without a terminal no shell is told, as none stops it
                if self.tty.is_none() { continue; }
                self.to_front(sys::group());
                self.tell(&format!("S {}\n", (st >> 8) & 0xff));
            }
            if got[1] == 0 { continue; }
            let mut b = [0u8; 4096];
            match self.c.read(&mut b) {
                Ok(n) if n > 0 => heard.extend_from_slice(&b[..n]),
                Err(e) if e.kind() == std::io::ErrorKind::Interrupted => continue,
                _ => return self.gone(),
            }
            while let Some(i) = heard.iter().position(|c| *c == b'\n') {
                let l = String::from_utf8_lossy(&heard[..i]).into_owned();
                heard.drain(..=i);
                self.word(&l);
            }
        }
    }

    /// The terminal's front given to a group, as the caller's shell does with
    /// its own: to itself at a job's stop and end, to the job when it goes on.
    fn to_front(&self, group: pid_t) { if let Some(t) = &self.tty { let _ = tty::set_front(t.as_raw_fd(), group); } }

    fn tell(&mut self, line: &str) { let _ = self.c.write_all(line.as_bytes()); }

    /// To the program's group on a terminal, as its keys send it; to the
    /// program alone without one, as a kill of its caller's pid would be.
    fn send(&self, s: i32) { let _ = sys::send_signal(if self.tty.is_some() { -self.p } else { self.p }, s); }

    /// The stand-in's lines: K N, a signal the caller's own process got; F and
    /// B, go on in front of the terminal or behind.
    fn word(&mut self, l: &str) {
        if let Some(s) = l.strip_prefix("K ").and_then(|s| s.parse().ok()) {
            if [SIGHUP, SIGINT, SIGQUIT, SIGTERM, SIGTSTP].contains(&s) { self.send(s); }
            return;
        }
        let Some(t) = self.tty.as_ref().map(|t| t.as_raw_fd()) else { return };
        match l {
            // still in front, with no stop before: it or a job of its stays so
            "F" if tty::front(t).is_ok_and(|g| g != sys::group()) => {}
            "F" => self.to_front(self.p),
            "B" => self.to_front(sys::group()),
            _ => return,
        }
        self.send(SIGCONT);
    }

    /// The program's end told. This process in front first: the kernel hangs
    /// up the group in front when a session's leader ends, and what the
    /// program left running is to live on.
    fn ended(&mut self, st: i32) {
        self.to_front(sys::group());
        let s = st & 0x7f;
        if s == 0 { self.tell(&format!("E {}\n", (st >> 8) & 0xff)); } else { self.tell(&format!("T {s}\nE {}\n", 128 + s)); }
    }

    /// The stand-in is gone: the hangup its terminal's end would give the
    /// program. Then this process ends, and so the kernel hangs up the group
    /// in front of the terminal, a job of the program's shell.
    fn gone(&mut self) {
        self.send(SIGHUP);
        self.send(SIGCONT);
    }
}
