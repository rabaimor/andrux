//! Waiting for many things at once: poll(2), and signals held back and read as
//! a file, signalfd(2), so none slips in between a look and a wait.
use super::{c, chk, pid, send_signal, set_signal, SIG_DFL};
pub use super::c::{SIGCHLD, SIGCONT, SIGHUP, SIGINT, SIGQUIT, SIGSTOP, SIGTERM, SIGTSTP, SIGTTIN, SIGTTOU, SIGWINCH};
use std::fs::File;
use std::io::{self, Read};
use std::os::fd::{AsRawFd, FromRawFd, RawFd};
use std::os::raw::{c_int, c_uint, c_ulong};

pub const IN: i16 = c::POLLIN;
pub const OUT: i16 = c::POLLOUT;
/// What poll says unasked: an error, or the other side gone.
pub const GONE: i16 = c::POLLERR | c::POLLHUP;

#[repr(C)]
struct pollfd {
    fd: c_int,
    events: i16,
    revents: i16,
}
as_c!(pollfd, size_pollfd, fd pollfd_fd, events pollfd_events, revents pollfd_revents);
// bionic's sigset_t is one long, a bit for each signal
const _: () = assert!(std::mem::size_of::<c_ulong>() == c::size_sigset_t && c::signalfd_siginfo_ssi_signo == 0, "a set of signals not as C has it");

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
/// how: SIG_BLOCK, held back beside those already; SIG_UNBLOCK, let through;
/// SIG_SETMASK, these alone held. SIGSTOP and SIGKILL the kernel leaves out by
/// itself.
fn hold(how: c_int, sigs: &[c_int]) -> io::Result<()> {
    chk(unsafe { sigprocmask(how, &mask(sigs), std::ptr::null_mut()) })
}
/// Every signal let through.
pub fn hold_none() -> io::Result<()> { hold(c::SIG_SETMASK, &[]) }

/// Signals held back from this process, read as a file's records instead.
pub struct Signals(File);

impl Signals {
    /// One the process ignores must not be among them: held back, it would be
    /// read here all the same.
    pub fn hold(sigs: &[c_int]) -> io::Result<Signals> {
        hold(c::SIG_BLOCK, sigs)?;
        let fd = unsafe { signalfd(-1, &mask(sigs), c::SFD_NONBLOCK | c::SFD_CLOEXEC) };
        chk(fd)?;
        Ok(Signals(unsafe { File::from_raw_fd(fd) }))
    }
    pub fn fd(&self) -> RawFd { self.0.as_raw_fd() }
    /// The next one that has come, none when none has.
    pub fn next(&self) -> Option<c_int> {
        // a struct signalfd_siginfo, its first word the signal's number
        let mut b = [0u8; c::size_signalfd_siginfo];
        match (&self.0).read(&mut b) {
            Ok(c::size_signalfd_siginfo) => Some(c_int::from_ne_bytes([b[0], b[1], b[2], b[3]])),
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
    let _ = hold(c::SIG_UNBLOCK, &[sig]);
    let _ = hold(c::SIG_BLOCK, &[sig]);
    cont.next().is_some()
}

/// The end of this process by sig, as its program ended by it; the whole
/// group gets it when the terminal would have sent it so. No core of its own.
pub fn end_by(sig: c_int, whole_group: bool) -> i32 {
    super::no_core();
    set_signal(sig, SIG_DFL);
    let _ = send_signal(if whole_group { 0 } else { pid() }, sig);
    let _ = hold(c::SIG_UNBLOCK, &[sig]);
    128 + sig
}
