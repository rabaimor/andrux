//! What passes between a caller and its program from the start to the end:
//! keys and output, signals, a stop and the going on after it. One wait for
//! all of it, and nothing done while nothing comes.
use super::term::{Got, Term};
use crate::sys;
use crate::sys::event::{self, Signals, GONE, IN, OUT};
use crate::sys::event::{SIGCONT, SIGHUP, SIGINT, SIGQUIT, SIGTERM, SIGTSTP, SIGTTIN, SIGTTOU, SIGWINCH};
use std::io::{Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::net::UnixStream;

/// As much as either direction holds back: each side is read on while the
/// other waits, so a long paste and a long output never wait for each other.
const ROOM: usize = 1 << 16;

pub enum End {
    Code(i32),
    /// The program ended by a signal; true when a key of the caller's
    /// terminal would have sent it to this process's whole group.
    Signal(i32, bool),
    Refused(String),
    Lost,
}

/// The caller's signals, held back from here on. One it ignored stays
/// ignored, so a su under nohup outlives its terminal. SIGCONT is apart, for
/// event::stop_group.
pub struct Held { sigs: Signals, cont: Signals }

pub fn hold(terminal: bool) -> std::io::Result<Held> {
    let mut sigs = vec![SIGHUP, SIGINT, SIGQUIT, SIGTERM];
    if terminal { sigs.extend([SIGTSTP, SIGWINCH]); }
    sigs.retain(|s| !sys::ignored(*s));
    Ok(Held { sigs: Signals::hold(&sigs)?, cont: Signals::hold(&[SIGCONT])? })
}

pub struct Relay {
    sud: UnixStream,
    held: Held,
    term: Option<Term>,
    /// The program's side has no one left; its terminal is not looked at.
    quiet: bool,
    shown: Vec<u8>,
    /// A "\r" of the program's output, held until the byte after it is known.
    cr: bool,
    typed: Vec<u8>,
    heard: Vec<u8>,
    /// The signal the program ended by, once sud said it.
    died: i32,
    /// SIGINT or SIGQUIT went on from here: the caller's group has had it.
    had: bool,
}

impl Relay {
    pub fn new(sud: UnixStream, held: Held, term: Option<Term>) -> Relay {
        Relay { sud, held, term, quiet: false, shown: vec![], cr: false, typed: vec![], heard: vec![], died: 0, had: false }
    }

    pub fn run(mut self) -> End {
        loop {
            let (mut own, mut pair) = ((-1, 0), (-1, 0));
            if let Some(t) = &self.term {
                let more = |b: &Vec<u8>| if b.len() < ROOM { IN } else { 0 };
                let some = |b: &Vec<u8>| if b.is_empty() { 0 } else { OUT };
                own = (t.own_fd(), if t.is_raw() { more(&self.typed) } else { 0 } | some(&self.shown));
                if !self.quiet { pair = (t.pair_fd(), more(&self.shown) | some(&self.typed)); }
            }
            let got = event::wait_for([(self.held.sigs.fd(), IN), (self.held.cont.fd(), IN), (self.sud.as_raw_fd(), IN), own, pair]);
            while let Some(s) = self.held.sigs.next() { self.signal(s); }
            if self.held.cont.next().is_some() { self.look(); }
            if got[3] != 0 || got[4] != 0 { self.pass(got[3], got[4]); }
            if got[2] != 0 { if let Some(end) = self.hear() { return self.last(end); } }
        }
    }

    /// The program's output, on its way to the caller's terminal. The pair ended
    /// each line with "\r\n"; while the caller's terminal does so too, the
    /// pair's "\r" is taken out again, or every line would carry two.
    fn take(&mut self, b: &[u8]) {
        let twice = self.term.as_ref().is_some_and(|t| t.ends_lines());
        for &c in b {
            if std::mem::take(&mut self.cr) && c != b'\n' { self.shown.push(b'\r'); }
            if twice && c == b'\r' { self.cr = true; } else { self.shown.push(c); }
        }
    }

    /// What has come on the caller's terminal and on the pair, taken and handed on.
    fn pass(&mut self, own: i16, pair: i16) {
        let mut b = [0u8; 16384];
        let mut gone = own & GONE != 0;
        if pair & (IN | GONE) != 0 {
            match self.term.as_ref().map(|t| t.read_program(&mut b)) {
                Some(Got::Some(n)) => self.take(&b[..n]),
                Some(Got::Gone) => self.quiet = true,
                _ => {}
            }
        }
        let Some(t) = &self.term else { return };
        if own & IN != 0 {
            match t.read_keys(&mut b) {
                Got::Some(n) => self.typed.extend_from_slice(&b[..n]),
                Got::Gone => gone = true,
                Got::Nothing => {}
            }
        }
        if !self.shown.is_empty() {
            match t.show(&self.shown) {
                Got::Some(n) => { self.shown.drain(..n); }
                Got::Gone => gone = true,
                Got::Nothing => {}
            }
        }
        if !self.typed.is_empty() {
            match t.hand_on(&self.typed) {
                Got::Some(n) => { self.typed.drain(..n); }
                Got::Gone => self.typed.clear(),
                Got::Nothing => {}
            }
        }
        if gone { self.hang_up(); }
    }

    /// The caller's terminal is gone: the pair closed, so the program's is too.
    fn hang_up(&mut self) {
        self.term = None;
        self.shown.clear();
        self.typed.clear();
    }

    /// All the program wrote shown, with what the pair still holds; what one
    /// it left running goes on writing is not waited for, past what a pair holds.
    fn show_all(&mut self) {
        let mut left = 2 * ROOM;
        while let Some(t) = &self.term {
            if !self.shown.is_empty() {
                let got = event::wait_for([(t.own_fd(), OUT)]);
                self.pass(got[0], 0);
                continue;
            }
            let mut b = [0u8; 16384];
            match t.read_program(&mut b) {
                Got::Some(n) if left > 0 => { left = left.saturating_sub(n); self.take(&b[..n]); }
                _ if std::mem::take(&mut self.cr) => self.shown.push(b'\r'),
                _ => return,
            }
        }
    }

    fn tell(&mut self, line: &str) { let _ = self.sud.write_all(line.as_bytes()); }

    fn signal(&mut self, s: i32) {
        if s == SIGWINCH {
            if let Some(t) = &self.term { t.size(); }
            return;
        }
        self.had |= s == SIGINT || s == SIGQUIT;
        self.tell(&format!("K {s}\n"));
    }

    /// Where this process stands by now, told to sud, which lets the program
    /// go on there: in front of its terminal, or behind.
    fn look(&mut self) {
        // what was written so far goes out under the settings it was made for
        if self.term.as_ref().is_some_and(|t| !t.is_raw()) { self.show_all(); }
        let front = self.term.as_mut().is_some_and(|t| t.look());
        self.tell(if front { "F\n" } else { "B\n" });
    }

    /// The program was stopped by signal n. From behind it may have asked for
    /// the terminal, which it gets at once if this process is in front. Any
    /// other stop is this group's too: its shell sees it, and it goes on from
    /// here at that shell's word.
    fn stopped(&mut self, n: i32) {
        let asks = n == SIGTTIN || n == SIGTTOU;
        if let Some(t) = &mut self.term {
            if n != SIGTSTP { t.wants = true; }
            if asks && t.in_front() { return self.look(); }
        }
        self.show_all();
        if let Some(t) = &mut self.term { t.back(); }
        let stood = event::stop_group(n, &self.held.cont);
        // no shell above brings this group to the front, ever: the kernel
        // answers such a read with an error, and here its terminal ends
        if asks && !stood { self.hang_up(); }
        if let Some(t) = &self.term { t.copy(); }
        self.look();
    }

    /// sud's lines: S N stopped, T N ended by a signal, E CODE, R WHY.
    fn hear(&mut self) -> Option<End> {
        let mut b = [0u8; 4096];
        match (&self.sud).read(&mut b) {
            Ok(0) => return Some(End::Lost),
            Ok(n) => self.heard.extend_from_slice(&b[..n]),
            Err(e) if e.kind() == std::io::ErrorKind::Interrupted => return None,
            Err(_) => return Some(End::Lost),
        }
        while let Some(i) = self.heard.iter().position(|c| *c == b'\n') {
            let l = String::from_utf8_lossy(&self.heard[..i]).into_owned();
            self.heard.drain(..=i);
            let (word, rest) = l.split_once(' ').unwrap_or((&l, ""));
            let n = rest.parse().unwrap_or(1);
            match word {
                "S" => self.stopped(n),
                "T" => self.died = n,
                "E" if self.died != 0 => return Some(End::Signal(self.died, false)),
                "E" => return Some(End::Code(n)),
                "R" => return Some(End::Refused(rest.to_string())),
                _ => {}
            }
        }
        None
    }

    /// The end: all shown, the settings back. A key that ended the program was
    /// a plain byte to a raw terminal, so nothing told this group; the
    /// terminal would have, and a script's loop ends only by that.
    fn last(mut self, end: End) -> End {
        let key = !self.had && self.term.as_ref().is_some_and(|t| t.is_raw());
        self.show_all();
        if let Some(t) = &mut self.term { t.back(); }
        match end {
            End::Signal(n, _) => End::Signal(n, key && (n == SIGINT || n == SIGQUIT)),
            e => e,
        }
    }
}
