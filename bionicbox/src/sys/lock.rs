//! One holder at a time: fcntl(2)'s record lock on a whole file. It is the
//! process's that took it and ends with it; a child forked meanwhile holds
//! nothing of it, so what outlives the holder never keeps the next one out.
use super::c::{EACCES, EAGAIN, F_GETLK, F_SETLK, F_SETLKW, F_WRLCK};
use super::{chk, pid_t};
use std::fs::{File, OpenOptions};
use std::io;
use std::os::fd::AsRawFd;
use std::os::raw::{c_int, c_long, c_short};
use std::os::unix::fs::OpenOptionsExt;

extern "C" {
    fn fcntl(fd: c_int, cmd: c_int, ...) -> c_int;
}

/// The kernel's struct flock, its offsets a long, so 32 bits on armv7.
#[repr(C)]
struct flock {
    kind: c_short,
    whence: c_short,
    start: c_long,
    len: c_long,
    pid: pid_t,
}
as_c!(flock, size_flock, kind flock_l_type, whence flock_l_whence, start flock_l_start, len flock_l_len, pid flock_l_pid);

pub struct Lock(File);

impl Lock {
    /// The file, made when it is not there; nothing held yet.
    pub fn open(path: &str) -> io::Result<Lock> {
        Ok(Lock(OpenOptions::new().read(true).write(true).create(true).truncate(false).mode(0o600).open(path)?))
    }
    fn ask(&self, cmd: c_int) -> io::Result<flock> {
        let mut l = flock { kind: F_WRLCK, whence: 0, start: 0, len: 0, pid: 0 };
        chk(unsafe { fcntl(self.0.as_raw_fd(), cmd, &mut l as *mut flock) })?;
        Ok(l)
    }
    /// Taken at once: true, or false while another process holds it.
    pub fn take(&self) -> io::Result<bool> {
        match self.ask(F_SETLK) {
            Ok(_) => Ok(true),
            Err(e) if matches!(e.raw_os_error(), Some(EAGAIN | EACCES)) => Ok(false),
            Err(e) => Err(e),
        }
    }
    /// Taken once it is free.
    pub fn wait(&self) -> io::Result<()> {
        loop {
            match self.ask(F_SETLKW) {
                Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
                r => return r.map(|_| ()),
            }
        }
    }
    /// The process that holds it, 0 when none does by now.
    pub fn holder(&self) -> pid_t { self.ask(F_GETLK).map_or(0, |l| if l.kind == F_WRLCK { l.pid } else { 0 }) }
}
