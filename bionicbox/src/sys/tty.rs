//! A terminal's calls, each an ioctl(2): its settings, its size, the group in
//! its foreground, a session's taking of it, and a new pair. Plain TCSETS
//! alone sets settings: Android's rules let an app make it on its own
//! terminals, and not the one that also flushes, TCSETSF.
use super::{chk, pid_t};
use std::fs::{File, OpenOptions};
use std::io;
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd, RawFd};
use std::os::raw::{c_int, c_uint};
use std::os::unix::fs::OpenOptionsExt;

extern "C" {
    fn ioctl(fd: c_int, req: c_int, ...) -> c_int;
}

const TCGETS: c_int = 0x5401;
const TCSETS: c_int = 0x5402;
const TIOCSCTTY: c_int = 0x540e;
const TIOCGPGRP: c_int = 0x540f;
const TIOCSPGRP: c_int = 0x5410;
const TIOCGWINSZ: c_int = 0x5413;
const TIOCSWINSZ: c_int = 0x5414;
const TIOCGPTN: c_int = 0x8004_5430_u32 as c_int;
const TIOCSPTLCK: c_int = 0x4004_5431;
/// The pair's other side opened by its master, with no path: Linux 4.13 on.
const TIOCGPTPEER: c_int = 0x5441;
const O_RDWR: c_int = 2;
const O_NOCTTY: c_int = 0o400;
pub const O_NONBLOCK: c_int = 0o4000;
const O_CLOEXEC: c_int = 0o2000000;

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

impl Settings {
    /// These as cfmakeraw(3) leaves them: every byte passed on as it is, no
    /// echo, no line kept, no key a signal. keep_output leaves the output's
    /// side as it was, for a terminal another program writes to as well.
    pub fn raw(&self, keep_output: bool) -> Settings {
        let mut s = *self;
        // IGNBRK BRKINT PARMRK ISTRIP INLCR IGNCR ICRNL IXON
        s.iflag &= !(0o1 | 0o2 | 0o10 | 0o40 | 0o100 | 0o200 | 0o400 | 0o2000);
        // OPOST
        if !keep_output { s.oflag &= !0o1; }
        // ISIG ICANON ECHO ECHONL IEXTEN
        s.lflag &= !(0o1 | 0o2 | 0o10 | 0o100 | 0o100000);
        // CSIZE and PARENB, then CS8
        s.cflag = s.cflag & !(0o60 | 0o400) | 0o60;
        // VTIME, VMIN: a read answers at the first byte
        s.cc[5] = 0;
        s.cc[6] = 1;
        s
    }
}

pub fn settings(fd: RawFd) -> io::Result<Settings> {
    let mut s = Settings { iflag: 0, oflag: 0, cflag: 0, lflag: 0, line: 0, cc: [0; 19] };
    chk(unsafe { ioctl(fd, TCGETS, &mut s as *mut Settings) })?;
    Ok(s)
}
/// On a pair's master it sets the other side, as every call here does.
pub fn set(fd: RawFd, s: &Settings) -> io::Result<()> { chk(unsafe { ioctl(fd, TCSETS, s as *const Settings) }) }

/// The size of one terminal given to another; the kernel tells the group in
/// front of the second, when it is a new one.
pub fn copy_size(from: RawFd, to: RawFd) -> io::Result<()> {
    let mut w = [0u16; 4];
    chk(unsafe { ioctl(from, TIOCGWINSZ, w.as_mut_ptr()) })?;
    chk(unsafe { ioctl(to, TIOCSWINSZ, w.as_ptr()) })
}

/// The group in the terminal's foreground. It answers a process whose own
/// terminal this is, and any on a master.
pub fn front(fd: RawFd) -> io::Result<pid_t> {
    let mut g: pid_t = 0;
    chk(unsafe { ioctl(fd, TIOCGPGRP, &mut g as *mut pid_t) })?;
    Ok(g)
}
pub fn set_front(fd: RawFd, group: pid_t) -> io::Result<()> { chk(unsafe { ioctl(fd, TIOCSPGRP, &group as *const pid_t) }) }

/// The terminal taken as this session's own; one another session has is left
/// to it, the 0.
pub fn take(fd: RawFd) -> io::Result<()> { chk(unsafe { ioctl(fd, TIOCSCTTY, 0 as c_int) }) }

pub fn is_master(fd: RawFd) -> bool {
    let mut n: c_uint = 0;
    unsafe { ioctl(fd, TIOCGPTN, &mut n as *mut c_uint) == 0 }
}

/// This process's own terminal, opened for it alone: what is set on this open
/// file, not to wait above all, is set on no one else's.
pub fn own() -> io::Result<File> { OpenOptions::new().read(true).write(true).custom_flags(O_NONBLOCK).open("/dev/tty") }

/// A new pair: its master, which never waits, and the terminal itself.
pub fn pair() -> io::Result<(File, OwnedFd)> {
    let m = OpenOptions::new().read(true).write(true).custom_flags(O_NONBLOCK | O_NOCTTY).open("/dev/ptmx")?;
    let unlocked: c_int = 0;
    chk(unsafe { ioctl(m.as_raw_fd(), TIOCSPTLCK, &unlocked as *const c_int) })?;
    let s = unsafe { ioctl(m.as_raw_fd(), TIOCGPTPEER, O_RDWR | O_NOCTTY | O_CLOEXEC) };
    chk(s)?;
    Ok((m, unsafe { OwnedFd::from_raw_fd(s) }))
}
