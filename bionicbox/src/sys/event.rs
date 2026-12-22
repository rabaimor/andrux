//! Waiting for many things at once: poll(2), and signals held back and read as
//! a file, signalfd(2), so none slips in between a look and a wait.
use super::{chk, pid, send_signal, set_signal, SIG_DFL};
use std::fs::File;
use std::io::{self, Read};
use std::os::fd::{AsRawFd, FromRawFd, RawFd};
use std::os::raw::{c_int, c_uint, c_ulong};

pub const IN: i16 = 1;
pub const OUT: i16 = 4;
/// What poll says unasked: an error, or the other side gone.
pub const GONE: i16 = 8 | 16;

pub const SIGHUP: c_int = 1;
pub const SIGINT: c_int = 2;
pub const SIGQUIT: c_int = 3;
pub const SIGTERM: c_int = 15;
pub const SIGCHLD: c_int = 17;
pub const SIGCONT: c_int = 18;
pub const SIGSTOP: c_int = 19;
pub const SIGTSTP: c_int = 20;
pub const SIGTTIN: c_int = 21;
pub const SIGTTOU: c_int = 22;
pub const SIGWINCH: c_int = 28;

#[repr(C)]
struct pollfd {
    fd: c_int,
    events: i16,
    revents: i16,
}

extern "C" {
    fn poll(fds: *mut pollfd, n: c_uint, ms: c_int) -> c_int;
    fn signalfd(fd: c_int, mask: *const c_ulong, flags: c_int) -> c_int;
    fn sigprocmask(how: c_int, set: *const c_ulong, old: *mut c_ulong) -> c_int;
}

/// Each file with what is waited for on it; back comes what each has, once
/// one has something. A file below 0 is passed over.
pub fn wait_for<const N: usize>(want: [(RawFd, i16); N]) -> [i16; N] {
    let mut p = want.map(|(fd, events)| pollfd { fd, events, revents: 0 });
    while unsafe { poll(p.as_mut_ptr(), N as c_uint, -1) } < 0 {
        if io::Error::last_os_error().kind() != io::ErrorKind::Interrupted { break; }
    }
    p.map(|p| p.revents)
}

fn mask(sigs: &[c_int]) -> c_ulong { sigs.iter().fold(0, |m, s| m | 1 << (s - 1)) }
/// how: 0, held back beside those already; 1, let through; 2, these alone
/// held. SIGSTOP and SIGKILL the kernel leaves out by itself.
fn hold(how: c_int, sigs: &[c_int]) -> io::Result<()> {
    chk(unsafe { sigprocmask(how, &mask(sigs), std::ptr::null_mut()) })
}
/// Every signal let through.
pub fn hold_none() -> io::Result<()> { hold(2, &[]) }

/// Signals held back from this process, read as a file's records instead.
pub struct Signals(File);

impl Signals {
    /// One the process ignores must not be among them: held back, it would be
    /// read here all the same.
    pub fn hold(sigs: &[c_int]) -> io::Result<Signals> {
        hold(0, sigs)?;
        // SFD_NONBLOCK, SFD_CLOEXEC
        let fd = unsafe { signalfd(-1, &mask(sigs), 0o4000 | 0o2000000) };
        chk(fd)?;
        Ok(Signals(unsafe { File::from_raw_fd(fd) }))
    }
    pub fn fd(&self) -> RawFd { self.0.as_raw_fd() }
    /// The next one that has come, none when none has.
    pub fn next(&self) -> Option<c_int> {
        // a struct signalfd_siginfo, its first word the signal's number
        let mut b = [0u8; 128];
        match (&self.0).read(&mut b) {
            Ok(128) => Some(c_int::from_ne_bytes([b[0], b[1], b[2], b[3]])),
            _ => None,
        }
    }
}

/// This process's whole group stopped by sig, as its terminal stops it. Back
/// once it goes on: true when it did stand still, false when the kernel
/// dropped the stop, as it does for a group with no shell above it. SIGCONT
/// tells the two apart: held back, it still lets a stopped process go on, and
/// is there to read after; `cont` holds it and no other, so none is lost here.
pub fn stop_group(sig: c_int, cont: &Signals) -> bool {
    while cont.next().is_some() {}
    let _ = send_signal(0, sig);
    let _ = hold(1, &[sig]);
    let _ = hold(0, &[sig]);
    cont.next().is_some()
}

/// The end of this process by sig, as its program ended by it; the whole
/// group gets it when the terminal would have sent it so. No core of its own.
pub fn end_by(sig: c_int, whole_group: bool) -> i32 {
    super::no_core();
    set_signal(sig, SIG_DFL);
    let _ = send_signal(if whole_group { 0 } else { pid() }, sig);
    let _ = hold(1, &[sig]);
    128 + sig
}
