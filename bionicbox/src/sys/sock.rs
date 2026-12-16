//! The unix socket's calls: the peer's numbers and groups as the kernel took
//! them at its connect, and open files sent beside a message (SCM_RIGHTS).
use super::{chk, gid_t, pid_t, uid_t};
use std::io;
use std::os::raw::{c_int, c_void};

extern "C" {
    fn getsockopt(fd: c_int, level: c_int, name: c_int, val: *mut c_void, len: *mut u32) -> c_int;
    fn sendmsg(fd: c_int, msg: *const msghdr, flags: c_int) -> isize;
    fn recvmsg(fd: c_int, msg: *mut msghdr, flags: c_int) -> isize;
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

pub const SOL_SOCKET: c_int = 1;
pub const SO_PEERCRED: c_int = 17;
pub const SCM_RIGHTS: c_int = 1;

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

