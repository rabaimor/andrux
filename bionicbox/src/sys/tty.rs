//! A terminal's calls, each an ioctl(2): its settings, its size, the group in
//! its foreground, a session's taking of it, and a new pair. Plain TCSETS
//! alone sets settings: Android's rules let an app make it on its own
//! terminals, and not the one that also flushes, TCSETSF.
use super::c::{self, O_CLOEXEC, O_NOCTTY, O_NONBLOCK, O_RDWR};
use super::{chk, pid_t};
use std::fs::{File, OpenOptions};
use std::io;
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd, RawFd};
use std::os::raw::{c_int, c_uint};
use std::os::unix::fs::OpenOptionsExt;

extern "C" {
    fn ioctl(fd: c_int, req: c_int, ...) -> c_int;
}

/// The kernel's struct termios, one form on the three processors.
#[repr(C)]
#[derive(Clone, Copy, PartialEq)]
pub struct Settings {
    iflag: c_uint,
    oflag: c_uint,
    cflag: c_uint,
    lflag: c_uint,
    line: u8,
    cc: [u8; 19],
}
as_c!(Settings, size_termios, iflag termios_c_iflag, oflag termios_c_oflag, cflag termios_c_cflag, lflag termios_c_lflag, line termios_c_line, cc termios_c_cc);

impl Settings {
    /// These as cfmakeraw(3) leaves them: every byte passed on as it is, no
    /// echo, no line kept, no key a signal. keep_output leaves the output's
    /// side as it was, for a terminal another program writes to as well.
    pub fn raw(&self, keep_output: bool) -> Settings {
        let mut s = *self;
        s.iflag &= !(c::IGNBRK | c::BRKINT | c::PARMRK | c::ISTRIP | c::INLCR | c::IGNCR | c::ICRNL | c::IXON);
        if !keep_output { s.oflag &= !c::OPOST; }
        s.lflag &= !(c::ISIG | c::ICANON | c::ECHO | c::ECHONL | c::IEXTEN);
        s.cflag = s.cflag & !(c::CSIZE | c::PARENB) | c::CS8;
        // a read answers at the first byte
        s.cc[c::VTIME] = 0;
        s.cc[c::VMIN] = 1;
        s
    }
}

pub fn settings(fd: RawFd) -> io::Result<Settings> {
    let mut s = Settings { iflag: 0, oflag: 0, cflag: 0, lflag: 0, line: 0, cc: [0; 19] };
    chk(unsafe { ioctl(fd, c::TCGETS, &mut s as *mut Settings) })?;
    Ok(s)
}
/// On a pair's master it sets the other side, as every call here does.
pub fn set(fd: RawFd, s: &Settings) -> io::Result<()> { chk(unsafe { ioctl(fd, c::TCSETS, s as *const Settings) }) }

/// The size of one terminal given to another; the kernel tells the group in
/// front of the second, when it is a new one.
pub fn copy_size(from: RawFd, to: RawFd) -> io::Result<()> {
    let mut w = [0u16; c::size_winsize / 2];
    chk(unsafe { ioctl(from, c::TIOCGWINSZ, w.as_mut_ptr()) })?;
    chk(unsafe { ioctl(to, c::TIOCSWINSZ, w.as_ptr()) })
}

/// The group in the terminal's foreground. It answers a process whose own
/// terminal this is, and any on a master.
pub fn front(fd: RawFd) -> io::Result<pid_t> {
    let mut g: pid_t = 0;
    chk(unsafe { ioctl(fd, c::TIOCGPGRP, &mut g as *mut pid_t) })?;
    Ok(g)
}
pub fn set_front(fd: RawFd, group: pid_t) -> io::Result<()> { chk(unsafe { ioctl(fd, c::TIOCSPGRP, &group as *const pid_t) }) }

/// The terminal taken as this session's own; one another session has is left
/// to it, the 0.
pub fn take(fd: RawFd) -> io::Result<()> { chk(unsafe { ioctl(fd, c::TIOCSCTTY, 0 as c_int) }) }

pub fn is_master(fd: RawFd) -> bool {
    let mut n: c_uint = 0;
    unsafe { ioctl(fd, c::TIOCGPTN, &mut n as *mut c_uint) == 0 }
}

/// This process's own terminal, opened for it alone: what is set on this open
/// file, not to wait above all, is set on no one else's.
pub fn own() -> io::Result<File> { OpenOptions::new().read(true).write(true).custom_flags(O_NONBLOCK).open("/dev/tty") }

/// A new pair: its master, which never waits, and the terminal itself.
pub fn pair() -> io::Result<(File, OwnedFd)> {
    let m = OpenOptions::new().read(true).write(true).custom_flags(O_NONBLOCK | O_NOCTTY).open("/dev/ptmx")?;
    let unlocked: c_int = 0;
    chk(unsafe { ioctl(m.as_raw_fd(), c::TIOCSPTLCK, &unlocked as *const c_int) })?;
    // the other side opened by its master, with no path: Linux 4.13 on; one
    // before knows no such word, and there it is opened by its number
    let s = unsafe { ioctl(m.as_raw_fd(), c::TIOCGPTPEER, O_RDWR | O_NOCTTY | O_CLOEXEC) };
    if s >= 0 { return Ok((m, unsafe { OwnedFd::from_raw_fd(s) })); }
    let e = io::Error::last_os_error();
    if !matches!(e.raw_os_error(), Some(c::ENOTTY | c::EINVAL)) { return Err(e); }
    let mut n: c_int = 0;
    chk(unsafe { ioctl(m.as_raw_fd(), c::TIOCGPTN, &mut n as *mut c_int) })?;
    let s = OpenOptions::new().read(true).write(true).custom_flags(O_NOCTTY).open(format!("/dev/pts/{n}"))?;
    Ok((m, s.into()))
}
