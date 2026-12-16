//! bionic's functions and the kernel's calls, declared by hand from the NDK's
//! headers: no crate. Each wrapper gives an io::Error with errno.

#![allow(non_camel_case_types)]
use std::ffi::{CStr, CString};
use std::io;
use std::os::raw::{c_char, c_int, c_long, c_uint, c_ulong, c_void};

pub type uid_t = c_uint;
pub type gid_t = c_uint;
pub type pid_t = c_int;

extern "C" {
    fn setns(fd: c_int, nstype: c_int) -> c_int;
    fn setgroups(size: usize, list: *const gid_t) -> c_int;
    fn setresuid(r: uid_t, e: uid_t, s: uid_t) -> c_int;
    fn setresgid(r: gid_t, e: gid_t, s: gid_t) -> c_int;
    fn getuid() -> uid_t;
    fn umask(mask: c_uint) -> c_uint;
    fn mount(src: *const c_char, tgt: *const c_char, fs: *const c_char, flags: c_ulong, data: *const c_void) -> c_int;
    fn umount2(tgt: *const c_char, flags: c_int) -> c_int;
    fn setxattr(path: *const c_char, name: *const c_char, value: *const c_void, size: usize, flags: c_int) -> c_int;
    fn setsid() -> pid_t;
    fn fork() -> pid_t;
    fn waitpid(pid: pid_t, status: *mut c_int, options: c_int) -> pid_t;
    fn kill(pid: pid_t, sig: c_int) -> c_int;
    fn ptrace(req: c_int, pid: pid_t, addr: *mut c_void, data: *mut c_void) -> c_long;
    fn getsockopt(fd: c_int, level: c_int, name: c_int, val: *mut c_void, len: *mut u32) -> c_int;
    fn sendmsg(fd: c_int, msg: *const msghdr, flags: c_int) -> isize;
    fn recvmsg(fd: c_int, msg: *mut msghdr, flags: c_int) -> isize;
    fn getpwnam(name: *const c_char) -> *const passwd;
    fn getpwuid(uid: uid_t) -> *const passwd;
    fn _exit(code: c_int) -> !;
    fn execve(path: *const c_char, argv: *const *const c_char, envp: *const *const c_char) -> c_int;
    fn chdir(path: *const c_char) -> c_int;
    fn fchdir(fd: c_int) -> c_int;
    fn dup2(a: c_int, b: c_int) -> c_int;
    fn close(fd: c_int) -> c_int;
    fn signal(sig: c_int, handler: usize) -> usize;
}

// bionic's struct passwd: LP64 has pw_gecos, LP32 not.
#[repr(C)]
pub struct passwd {
    pub pw_name: *const c_char,
    pub pw_passwd: *const c_char,
    pub pw_uid: uid_t,
    pub pw_gid: gid_t,
    #[cfg(target_pointer_width = "64")]
    pub pw_gecos: *const c_char,
    pub pw_dir: *const c_char,
    pub pw_shell: *const c_char,
}

#[repr(C)]
pub struct iovec {
    pub base: *mut c_void,
    pub len: usize,
}
#[repr(C)]
pub struct msghdr {
    pub name: *mut c_void,
    pub namelen: u32,
    pub iov: *mut iovec,
    pub iovlen: usize,
    pub control: *mut c_void,
    pub controllen: usize,
    pub flags: c_int,
}

pub const CLONE_NEWNS: c_int = 0x0002_0000;
pub const MS_NOSUID: c_ulong = 2;
pub const MS_NODEV: c_ulong = 4;
pub const SOL_SOCKET: c_int = 1;
pub const SO_PEERCRED: c_int = 17;
pub const SCM_RIGHTS: c_int = 1;
pub const SIGKILL: c_int = 9;
pub const SIGTRAP: c_int = 5;
pub const SIG_DFL: usize = 0;
pub const SIG_IGN: usize = 1;

fn chk(r: c_int) -> io::Result<()> {
    if r == -1 { Err(io::Error::last_os_error()) } else { Ok(()) }
}
pub fn cs(s: &str) -> CString {
    CString::new(s).unwrap_or_else(|_| CString::new("?").unwrap())
}

pub fn setns_mnt(fd: c_int) -> io::Result<()> { chk(unsafe { setns(fd, CLONE_NEWNS) }) }
pub fn set_groups(g: &[gid_t]) -> io::Result<()> { chk(unsafe { setgroups(g.len(), g.as_ptr()) }) }
pub fn set_resuid(r: uid_t, e: uid_t, s: uid_t) -> io::Result<()> { chk(unsafe { setresuid(r, e, s) }) }
pub fn set_resgid(r: gid_t, e: gid_t, s: gid_t) -> io::Result<()> { chk(unsafe { setresgid(r, e, s) }) }
pub fn uid() -> uid_t { unsafe { getuid() } }
pub fn set_umask(m: u32) -> u32 { unsafe { umask(m as c_uint) as u32 } }
pub fn mount_tmpfs(tgt: &str, opts: &str) -> io::Result<()> {
    let (s, t, d) = (cs("tmpfs"), cs(tgt), cs(opts));
    chk(unsafe { mount(s.as_ptr(), t.as_ptr(), s.as_ptr(), MS_NOSUID | MS_NODEV, d.as_ptr() as *const c_void) })
}
pub fn unmount(tgt: &str) -> io::Result<()> { let t = cs(tgt); chk(unsafe { umount2(t.as_ptr(), 0) }) }
pub fn set_label(path: &str, label: &str) -> io::Result<()> {
    let (p, n) = (cs(path), cs("security.selinux"));
    chk(unsafe { setxattr(p.as_ptr(), n.as_ptr(), label.as_ptr() as *const c_void, label.len(), 0) })
}
pub fn new_session() -> io::Result<()> { chk(unsafe { setsid() }) }
pub fn do_fork() -> io::Result<pid_t> {
    let p = unsafe { fork() };
    if p < 0 { Err(io::Error::last_os_error()) } else { Ok(p) }
}
pub fn wait(pid: pid_t, opts: c_int) -> io::Result<(pid_t, c_int)> {
    let mut st: c_int = 0;
    loop {
        let r = unsafe { waitpid(pid, &mut st, opts) };
        if r < 0 {
            let e = io::Error::last_os_error();
            if e.raw_os_error() == Some(4) { continue; }
            return Err(e);
        }
        return Ok((r, st));
    }
}
pub fn send_signal(pid: pid_t, sig: c_int) -> io::Result<()> { chk(unsafe { kill(pid, sig) }) }
pub fn exit_now(code: i32) -> ! { unsafe { _exit(code) } }
pub fn set_signal(sig: c_int, h: usize) { unsafe { signal(sig, h); } }
pub fn change_dir_fd(fd: c_int) -> io::Result<()> { chk(unsafe { fchdir(fd) }) }
pub fn change_dir(p: &str) -> io::Result<()> { let c = cs(p); chk(unsafe { chdir(c.as_ptr()) }) }
pub fn dup_to(a: c_int, b: c_int) -> io::Result<()> { chk(unsafe { dup2(a, b) }) }
pub fn close_fd(a: c_int) { unsafe { close(a); } }

pub fn pt(req: c_int, pid: pid_t, addr: usize, data: usize) -> io::Result<c_long> {
    // PEEK requests return data in the result: errno tells an error
    unsafe { *errno_loc() = 0 };
    let r = unsafe { ptrace(req, pid, addr as *mut c_void, data as *mut c_void) };
    if r == -1 && unsafe { *errno_loc() } != 0 { Err(io::Error::last_os_error()) } else { Ok(r) }
}
extern "C" {
    #[link_name = "__errno"]
    fn errno_loc() -> *mut c_int;
}

/// The peer of a unix socket: pid, uid, gid.
pub fn peer(fd: c_int) -> io::Result<(pid_t, uid_t, gid_t)> {
    let mut v = [0u32; 3];
    let mut len: u32 = 12;
    chk(unsafe { getsockopt(fd, SOL_SOCKET, SO_PEERCRED, v.as_mut_ptr() as *mut c_void, &mut len) })?;
    Ok((v[0] as pid_t, v[1], v[2]))
}
pub const SO_PEERGROUPS: c_int = 59;
/// The peer's groups as the kernel took them at its connect, Linux 4.13 on.
pub fn peer_groups(fd: c_int) -> io::Result<Vec<gid_t>> {
    let mut v = vec![0 as gid_t; 256];
    loop {
        let mut len = (v.len() * 4) as u32;
        let r = unsafe { getsockopt(fd, SOL_SOCKET, SO_PEERGROUPS, v.as_mut_ptr() as *mut c_void, &mut len) };
        if r == 0 { v.truncate(len as usize / 4); return Ok(v); }
        let e = io::Error::last_os_error();
        // ERANGE: len now says how much the list needs
        if e.raw_os_error() == Some(34) && (len as usize / 4) > v.len() { v.resize(len as usize / 4, 0); continue; }
        return Err(e);
    }
}

const CMSG_HDR: usize = std::mem::size_of::<usize>() + 2 * std::mem::size_of::<c_int>();
fn cmsg_align(n: usize) -> usize { let a = std::mem::size_of::<usize>(); (n + a - 1) & !(a - 1) }

/// One message with open files beside it.
pub fn send_with_fds(sock: c_int, data: &[u8], fds: &[c_int]) -> io::Result<()> {
    let dlen = fds.len() * 4;
    let mut ctl = vec![0u8; cmsg_align(CMSG_HDR) + cmsg_align(dlen)];
    let clen = cmsg_align(CMSG_HDR) + dlen;
    ctl[..std::mem::size_of::<usize>()].copy_from_slice(&clen.to_ne_bytes());
    let o = std::mem::size_of::<usize>();
    ctl[o..o + 4].copy_from_slice(&SOL_SOCKET.to_ne_bytes());
    ctl[o + 4..o + 8].copy_from_slice(&SCM_RIGHTS.to_ne_bytes());
    let h = cmsg_align(CMSG_HDR);
    for (i, f) in fds.iter().enumerate() {
        ctl[h + 4 * i..h + 4 * i + 4].copy_from_slice(&f.to_ne_bytes());
    }
    let mut iov = iovec { base: data.as_ptr() as *mut c_void, len: data.len() };
    let m = msghdr { name: std::ptr::null_mut(), namelen: 0, iov: &mut iov, iovlen: 1, control: ctl.as_mut_ptr() as *mut c_void, controllen: ctl.len(), flags: 0 };
    let r = unsafe { sendmsg(sock, &m, 0) };
    if r < 0 { return Err(io::Error::last_os_error()); }
    if r as usize != data.len() { return Err(io::Error::new(io::ErrorKind::Other, "a short send")); }
    Ok(())
}

/// One message and the open files beside it.
pub fn recv_with_fds(sock: c_int, buf: &mut [u8], maxfds: usize) -> io::Result<(usize, Vec<c_int>)> {
    let mut ctl = vec![0u8; cmsg_align(CMSG_HDR) + cmsg_align(maxfds * 4)];
    let mut iov = iovec { base: buf.as_mut_ptr() as *mut c_void, len: buf.len() };
    let mut m = msghdr { name: std::ptr::null_mut(), namelen: 0, iov: &mut iov, iovlen: 1, control: ctl.as_mut_ptr() as *mut c_void, controllen: ctl.len(), flags: 0 };
    let r = unsafe { recvmsg(sock, &mut m, 0x4000_0000 /* MSG_CMSG_CLOEXEC */) };
    if r < 0 { return Err(io::Error::last_os_error()); }
    let mut fds = Vec::new();
    let got = m.controllen;
    if got >= cmsg_align(CMSG_HDR) {
        let o = std::mem::size_of::<usize>();
        let clen = usize::from_ne_bytes(ctl[..o].try_into().unwrap());
        let lvl = c_int::from_ne_bytes(ctl[o..o + 4].try_into().unwrap());
        let typ = c_int::from_ne_bytes(ctl[o + 4..o + 8].try_into().unwrap());
        if lvl == SOL_SOCKET && typ == SCM_RIGHTS && clen >= cmsg_align(CMSG_HDR) {
            let n = (clen - cmsg_align(CMSG_HDR)) / 4;
            let h = cmsg_align(CMSG_HDR);
            for i in 0..n {
                fds.push(c_int::from_ne_bytes(ctl[h + 4 * i..h + 4 * i + 4].try_into().unwrap()));
            }
        }
    }
    Ok((r as usize, fds))
}

/// bionic's own name of a user, by number: Android's table, apps by its rules.
pub fn name_of_uid(u: uid_t) -> Option<String> {
    let p = unsafe { getpwuid(u) };
    if p.is_null() { return None; }
    Some(unsafe { CStr::from_ptr((*p).pw_name) }.to_string_lossy().into_owned())
}
/// bionic's own number and group of a name.
pub fn ids_of_name(n: &str) -> Option<(uid_t, gid_t)> {
    let c = cs(n);
    let p = unsafe { getpwnam(c.as_ptr()) };
    if p.is_null() { return None; }
    Some(unsafe { ((*p).pw_uid, (*p).pw_gid) })
}

/// execve with the given words and environment, nothing else.
pub fn exec(path: &str, argv: &[String], env: &[String]) -> io::Error {
    let p = cs(path);
    let a: Vec<CString> = argv.iter().map(|s| cs(s)).collect();
    let e: Vec<CString> = env.iter().map(|s| cs(s)).collect();
    let mut ap: Vec<*const c_char> = a.iter().map(|s| s.as_ptr()).collect();
    ap.push(std::ptr::null());
    let mut ep: Vec<*const c_char> = e.iter().map(|s| s.as_ptr()).collect();
    ep.push(std::ptr::null());
    unsafe { execve(p.as_ptr(), ap.as_ptr(), ep.as_ptr()) };
    io::Error::last_os_error()
}
