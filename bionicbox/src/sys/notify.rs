//! Folders watched, inotify(7): the kernel tells when a file in one is written
//! or put in place, and poll waits for that as for any file.
use super::{c, chk};
use std::ffi::CString;
use std::fs::File;
use std::io::{self, Read};
use std::os::fd::{AsRawFd, FromRawFd, RawFd};
use std::os::raw::{c_char, c_int};

/// A file there was open for writing and is closed.
pub const WRITTEN: u32 = c::IN_CLOSE_WRITE;
/// A file was renamed into it.
pub const PLACED: u32 = c::IN_MOVED_TO;

extern "C" {
    fn inotify_init1(flags: c_int) -> c_int;
    fn inotify_add_watch(fd: c_int, path: *const c_char, mask: u32) -> c_int;
}

pub struct Folders(File);

impl Folders {
    /// Each that is there, for what stands beside it; the last one's error
    /// when none could be watched.
    pub fn watch(which: &[(String, u32)]) -> io::Result<Folders> {
        let fd = unsafe { inotify_init1(c::IN_NONBLOCK | c::IN_CLOEXEC) };
        chk(fd)?;
        let f = Folders(unsafe { File::from_raw_fd(fd) });
        let (mut any, mut last) = (false, io::Error::from(io::ErrorKind::NotFound));
        for (p, what) in which {
            let p = CString::new(p.as_str())?;
            match chk(unsafe { inotify_add_watch(fd, p.as_ptr(), *what) }) {
                Ok(_) => any = true,
                Err(e) => last = e,
            }
        }
        if any { Ok(f) } else { Err(last) }
    }
    pub fn fd(&self) -> RawFd { self.0.as_raw_fd() }
    /// What came, read off, so that poll waits for the next: of each, what was
    /// done and the file's name.
    pub fn read_off(&self) -> Vec<(u32, String)> {
        let (mut b, mut all) = ([0u8; 4096], Vec::new());
        while let Ok(n @ 1..) = (&self.0).read(&mut b) {
            // struct inotify_event, 4 bytes each: the watch, what was done, a
            // cookie, the name's room; then the name, filled up with zeros
            let mut e = &b[..n];
            while e.len() >= 16 {
                let word = |i: usize| u32::from_ne_bytes([e[i], e[i + 1], e[i + 2], e[i + 3]]);
                let end = (16 + word(12) as usize).min(e.len());
                let name = e[16..end].split(|c| *c == 0).next().unwrap_or_default();
                all.push((word(4), String::from_utf8_lossy(name).into_owned()));
                e = &e[end..];
            }
        }
        all
    }
}
