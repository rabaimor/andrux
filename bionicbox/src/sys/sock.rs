//! The unix socket's calls: the peer's numbers and groups as the kernel took
//! them at its connect, open files sent beside a message (SCM_RIGHTS), and
//! the sender's own numbers, checked by the kernel (SCM_CREDENTIALS).
use super::c::{self, SCM_CREDENTIALS, SCM_RIGHTS, SOL_SOCKET};
use super::{chk, gid_t, pid_t, uid_t};
use std::io;
use std::os::raw::{c_int, c_void};

extern "C" {
    fn getsockopt(fd: c_int, level: c_int, name: c_int, val: *mut c_void, len: *mut u32) -> c_int;
    fn setsockopt(fd: c_int, level: c_int, name: c_int, val: *const c_void, len: u32) -> c_int;
    fn sendmsg(fd: c_int, msg: *const msghdr, flags: c_int) -> isize;
    fn recvmsg(fd: c_int, msg: *mut msghdr, flags: c_int) -> isize;
}

#[repr(C)]
pub struct iovec {
    pub base: *mut c_void,
    pub len: usize,
}
as_c!(iovec, size_iovec, base iovec_iov_base, len iovec_iov_len);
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
as_c!(msghdr, size_msghdr, name msghdr_msg_name, namelen msghdr_msg_namelen, iov msghdr_msg_iov, iovlen msghdr_msg_iovlen,
    control msghdr_msg_control, controllen msghdr_msg_controllen, flags msghdr_msg_flags);

/// A sender's numbers as unix(7)'s ucred: pid, uid, gid, a word each.
pub type Cred = (pid_t, uid_t, gid_t);
const _: () = assert!(c::size_ucred == 12 && c::ucred_pid == 0 && c::ucred_uid == 4 && c::ucred_gid == 8, "a sender's numbers not as C has them");

/// The kernel hands on each sender's numbers with its messages from now
/// on: those it stated, or else its real uid and gid. A socket accepted
/// from a listener so set has it too.
pub fn pass_creds(fd: c_int) -> io::Result<()> {
    let on: c_int = 1;
    chk(unsafe { setsockopt(fd, SOL_SOCKET, c::SO_PASSCRED, &on as *const c_int as *const c_void, 4) })
}

/// The peer of a unix socket: pid, uid, gid.
pub fn peer(fd: c_int) -> io::Result<(pid_t, uid_t, gid_t)> {
    let mut v = [0u32; 3];
    let mut len = c::size_ucred as u32;
    chk(unsafe { getsockopt(fd, SOL_SOCKET, c::SO_PEERCRED, v.as_mut_ptr() as *mut c_void, &mut len) })?;
    Ok((v[0] as pid_t, v[1], v[2]))
}
/// Whether an error is the kernel's that it knows no such socket option.
pub fn no_such_option(e: &io::Error) -> bool { e.raw_os_error() == Some(c::ENOPROTOOPT) }
/// The peer's groups as the kernel took them at its connect, Linux 4.13 on.
pub fn peer_groups(fd: c_int) -> io::Result<Vec<gid_t>> {
    let mut v = vec![0 as gid_t; 256];
    loop {
        let mut len = (v.len() * 4) as u32;
        let r = unsafe { getsockopt(fd, SOL_SOCKET, c::SO_PEERGROUPS, v.as_mut_ptr() as *mut c_void, &mut len) };
        if r == 0 { v.truncate(len as usize / 4); return Ok(v); }
        let e = io::Error::last_os_error();
        // ERANGE: len now says how much the list needs
        if e.raw_os_error() == Some(c::ERANGE) && (len as usize / 4) > v.len() { v.resize(len as usize / 4, 0); continue; }
        return Err(e);
    }
}

// a control message's head: its length, a usize, then its level and its type
const _: () = assert!(c::cmsghdr_cmsg_len == 0 && c::cmsghdr_cmsg_level == std::mem::size_of::<usize>() && c::cmsghdr_cmsg_type == c::cmsghdr_cmsg_level + 4
    && c::size_cmsghdr == c::cmsghdr_cmsg_type + 4, "a control message's head not as C has it");
const CMSG_HDR: usize = c::size_cmsghdr;
fn cmsg_align(n: usize) -> usize { (n + c::cmsg_alignto - 1) & !(c::cmsg_alignto - 1) }
fn space(n: usize) -> usize { cmsg_align(CMSG_HDR) + cmsg_align(n) }

/// One control message of the socket level appended to ctl.
fn put(ctl: &mut Vec<u8>, typ: c_int, data: &[u8]) {
    let at = ctl.len();
    ctl.resize(at + space(data.len()), 0);
    let o = std::mem::size_of::<usize>();
    ctl[at..at + o].copy_from_slice(&(cmsg_align(CMSG_HDR) + data.len()).to_ne_bytes());
    ctl[at + o..at + o + 4].copy_from_slice(&SOL_SOCKET.to_ne_bytes());
    ctl[at + o + 4..at + o + 8].copy_from_slice(&typ.to_ne_bytes());
    let h = at + cmsg_align(CMSG_HDR);
    ctl[h..h + data.len()].copy_from_slice(data);
}

/// One message with open files beside it, and the sender's numbers stated
/// as SCM_CREDENTIALS, which the kernel refuses unless the sender holds
/// them: its own pid, a uid and a gid among its real, effective and saved.
pub fn send_with_fds(sock: c_int, data: &[u8], fds: &[c_int], cred: Option<Cred>) -> io::Result<()> {
    let mut ctl = Vec::new();
    let b: Vec<u8> = fds.iter().flat_map(|f| f.to_ne_bytes()).collect();
    put(&mut ctl, SCM_RIGHTS, &b);
    if let Some((p, u, g)) = cred {
        let b: Vec<u8> = [p.to_ne_bytes(), u.to_ne_bytes(), g.to_ne_bytes()].concat();
        put(&mut ctl, SCM_CREDENTIALS, &b);
    }
    let mut iov = iovec { base: data.as_ptr() as *mut c_void, len: data.len() };
    let m = msghdr { name: std::ptr::null_mut(), namelen: 0, iov: &mut iov, iovlen: 1, control: ctl.as_mut_ptr() as *mut c_void, controllen: ctl.len(), flags: 0 };
    let r = unsafe { sendmsg(sock, &m, 0) };
    if r < 0 { return Err(io::Error::last_os_error()); }
    if r as usize != data.len() { return Err(io::Error::new(io::ErrorKind::Other, "a short send")); }
    Ok(())
}

/// One message, the open files beside it, and its sender's numbers when the
/// receiving socket asked for them by pass_creds.
pub fn recv_with_fds(sock: c_int, buf: &mut [u8], maxfds: usize) -> io::Result<(usize, Vec<c_int>, Option<Cred>)> {
    let mut ctl = vec![0u8; space(maxfds * 4) + space(c::size_ucred)];
    let mut iov = iovec { base: buf.as_mut_ptr() as *mut c_void, len: buf.len() };
    let mut m = msghdr { name: std::ptr::null_mut(), namelen: 0, iov: &mut iov, iovlen: 1, control: ctl.as_mut_ptr() as *mut c_void, controllen: ctl.len(), flags: 0 };
    let r = unsafe { recvmsg(sock, &mut m, c::MSG_CMSG_CLOEXEC) };
    if r < 0 { return Err(io::Error::last_os_error()); }
    let (mut fds, mut cred) = (Vec::new(), None);
    let (got, o, hl) = (m.controllen.min(ctl.len()), std::mem::size_of::<usize>(), cmsg_align(CMSG_HDR));
    let word = |a: usize| u32::from_ne_bytes(ctl[a..a + 4].try_into().unwrap());
    let mut at = 0;
    while at + hl <= got {
        let clen = usize::from_ne_bytes(ctl[at..at + o].try_into().unwrap());
        if clen < hl || at + clen > got { break; }
        let (lvl, typ, n) = (word(at + o) as c_int, word(at + o + 4) as c_int, clen - hl);
        if lvl == SOL_SOCKET && typ == SCM_RIGHTS {
            fds.extend((0..n / 4).map(|i| word(at + hl + 4 * i) as c_int));
        } else if lvl == SOL_SOCKET && typ == SCM_CREDENTIALS && n >= c::size_ucred {
            cred = Some((word(at + hl) as pid_t, word(at + hl + 4), word(at + hl + 8)));
        }
        at += cmsg_align(clen);
    }
    Ok((r as usize, fds, cred))
}
