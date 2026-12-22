//! The caller's terminal, and the one the program gets in its place: a pair
//! this process opens, as run0's client does, so nothing of root's is handed
//! to a caller and the terminal's owner and label are the caller's own.
//! The caller's is opened anew, /dev/tty, so that "never wait" is set on no
//! one else's open file.
use crate::sys::{self, tty};
use std::fs::File;
use std::io::{ErrorKind, Read, Write};
use std::mem::ManuallyDrop;
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd, RawFd};
use std::os::unix::fs::FileTypeExt;

pub struct Term {
    own: File,
    pair: File,
    /// The program's side, until it is handed over.
    pub side: Option<OwnedFd>,
    /// While the caller's terminal is raw: the settings to put back, and the
    /// raw ones as the kernel took them.
    kept: Option<(tty::Settings, tty::Settings)>,
    /// Input or output a pipe or a socket: another program shares the terminal.
    shared: bool,
    /// Whether the program is to have the terminal once this process is in front.
    pub wants: bool,
}

/// Whether one of this process's files, 0, 1 or 2, is its own terminal: it
/// answers with a foreground group, and is no master, which answers any.
fn is_own(fd: RawFd) -> bool { tty::front(fd).is_ok() && !tty::is_master(fd) }

fn is_pipe(fd: RawFd) -> bool {
    let f = ManuallyDrop::new(unsafe { File::from_raw_fd(fd) });
    f.metadata().map(|m| m.file_type().is_fifo() || m.file_type().is_socket()).unwrap_or(false)
}

/// What a read or a write that never waits came to.
pub enum Got { Some(usize), Nothing, Gone }

fn got(r: std::io::Result<usize>) -> Got {
    match r {
        Ok(0) => Got::Gone,
        Ok(n) => Got::Some(n),
        Err(e) if matches!(e.kind(), ErrorKind::WouldBlock | ErrorKind::Interrupted) => Got::Nothing,
        Err(_) => Got::Gone,
    }
}

impl Term {
    /// None without a terminal, or where no pair can be had.
    pub fn open() -> Option<Term> {
        let own = tty::own().ok()?;
        let (pair, side) = tty::pair().ok()?;
        let shared = is_pipe(0) || is_pipe(1);
        // sudo's rule: with a pipe the program starts behind and gets the
        // terminal when it asks for it; so too in a script's group with
        // another input, which may be a job in the background
        let wants = !shared && (is_own(0) || sys::group() == sys::pid());
        let t = Term { own, pair, side: Some(side), kept: None, shared, wants };
        t.copy();
        Some(t)
    }

    pub fn own_fd(&self) -> RawFd { self.own.as_raw_fd() }
    pub fn pair_fd(&self) -> RawFd { self.pair.as_raw_fd() }
    pub fn is_raw(&self) -> bool { self.kept.is_some() }
    /// Whether the caller's terminal still does its own work on output, the
    /// "\r" before each "\n" above all.
    pub fn ends_lines(&self) -> bool { !self.is_raw() || self.shared }

    /// 0, 1 and 2 for the program: the new terminal for each that is the
    /// caller's own, any other as it is.
    pub fn files(&self) -> [RawFd; 3] {
        let side = self.side.as_ref().map_or(-1, |s| s.as_raw_fd());
        [0, 1, 2].map(|fd| if is_own(fd) { side } else { fd })
    }

    /// Whether this process's group is the one in front of its terminal.
    pub fn in_front(&self) -> bool { tty::front(self.own_fd()).is_ok_and(|g| g == sys::group()) }

    /// The caller's settings and size given to the pair.
    pub fn copy(&self) {
        if let Ok(s) = tty::settings(self.own_fd()) { let _ = tty::set(self.pair_fd(), &s); }
        self.size();
    }
    pub fn size(&self) { let _ = tty::copy_size(self.own_fd(), self.pair_fd()); }

    /// The caller's terminal raw, its settings kept: the program's own does
    /// the echo, the lines and the keys from here on. Only in front.
    pub fn raw(&mut self) {
        let Ok(now) = tty::settings(self.own_fd()) else { return };
        // still as set here: what was before it stays what goes back
        if self.kept.is_some_and(|(_, set)| set == now) { return; }
        if tty::set(self.own_fd(), &now.raw(self.shared)).is_err() { return; }
        self.kept = tty::settings(self.own_fd()).ok().map(|set| (now, set));
    }
    /// The settings put back, by a group still in front; behind, the terminal
    /// is another's by now, and its settings that one's.
    pub fn back(&mut self) {
        if let Some((old, _)) = self.kept.take() { if self.in_front() { let _ = tty::set(self.own_fd(), &old); } }
    }
    /// Whether the program goes to the front now: this process is there, and
    /// the program is to have the terminal. Raw then; else left alone.
    pub fn look(&mut self) -> bool {
        let front = self.wants && self.in_front();
        if front { self.raw() } else { self.kept = None }
        front
    }

    pub fn read_keys(&self, b: &mut [u8]) -> Got { got((&self.own).read(b)) }
    pub fn read_program(&self, b: &mut [u8]) -> Got { got((&self.pair).read(b)) }
    pub fn show(&self, b: &[u8]) -> Got { got((&self.own).write(b)) }
    pub fn hand_on(&self, b: &[u8]) -> Got { got((&self.pair).write(b)) }
}
