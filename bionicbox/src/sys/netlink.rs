//! The kernel's routing rules by rtnetlink(7), what ip rule shows and sets:
//! all read, one taken out by the very bytes the kernel gave for it, as
//! netd's own flush does, so of eight alike but for a user's range the right
//! one goes, and one put in. Each request is answered before the next.
use std::io;
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::os::raw::{c_int, c_void};

extern "C" {
    fn socket(domain: c_int, kind: c_int, protocol: c_int) -> c_int;
    fn send(fd: c_int, buf: *const c_void, n: usize, flags: c_int) -> isize;
    fn recv(fd: c_int, buf: *mut c_void, n: usize, flags: c_int) -> isize;
}

const AF_NETLINK: c_int = 16;
const SOCK_RAW: c_int = 3;
const SOCK_CLOEXEC: c_int = 0o2000000;
const NETLINK_ROUTE: c_int = 0;
const HEAD: usize = 16;
const RULE_HEAD: usize = 12;
const NLMSG_ERROR: u16 = 2;
const NLMSG_DONE: u16 = 3;
const RTM_NEWRULE: u16 = 32;
const RTM_DELRULE: u16 = 33;
const RTM_GETRULE: u16 = 34;
const REQUEST: u16 = 1;
const ACK: u16 = 4;
const DUMP: u16 = 0x300;
const CREATE_NEW: u16 = 0x400 | 0x200;
const FRA_PRIORITY: u16 = 6;
const FRA_TABLE: u16 = 15;
const FRA_PROTOCOL: u16 = 21;
const FR_ACT_TO_TBL: u8 = 1;
const RTPROT_KERNEL: u8 = 2;

/// A rule as the kernel gave it, its priority read out of it.
pub struct Rule { pub pref: u32, bytes: Vec<u8> }

fn family(v6: bool) -> u8 { if v6 { 10 } else { 2 } }
fn at<const N: usize>(b: &[u8], i: usize) -> Option<[u8; N]> { b.get(i..i + N)?.try_into().ok() }
fn padded(n: usize) -> usize { (n + 3) & !3 }
fn attribute(to: &mut Vec<u8>, kind: u16, value: &[u8]) {
    to.extend(((4 + value.len()) as u16).to_ne_bytes());
    to.extend(kind.to_ne_bytes());
    to.extend(value);
    to.resize(padded(to.len()), 0);
}
/// FRA_PRIORITY among a rule's attributes; without one it is 0.
fn priority(rule: &[u8]) -> u32 {
    let mut i = RULE_HEAD;
    while let (Some(n), Some(kind)) = (at::<2>(rule, i).map(u16::from_ne_bytes), at::<2>(rule, i + 2).map(u16::from_ne_bytes)) {
        if n < 4 { break; }
        if kind == FRA_PRIORITY { return at::<4>(rule, i + 4).map_or(0, u32::from_ne_bytes); }
        i += padded(n as usize);
    }
    0
}

struct Netlink { fd: OwnedFd, seq: u32 }

impl Netlink {
    fn open() -> io::Result<Netlink> {
        let fd = unsafe { socket(AF_NETLINK, SOCK_RAW | SOCK_CLOEXEC, NETLINK_ROUTE) };
        if fd < 0 { return Err(io::Error::last_os_error()); }
        Ok(Netlink { fd: unsafe { OwnedFd::from_raw_fd(fd) }, seq: 0 })
    }
    /// One request and its whole answer, each message's body handed to `each`.
    fn ask(&mut self, kind: u16, flags: u16, body: &[u8], mut each: impl FnMut(&[u8])) -> io::Result<()> {
        self.seq += 1;
        let mut m = Vec::with_capacity(HEAD + body.len());
        m.extend(((HEAD + body.len()) as u32).to_ne_bytes());
        m.extend(kind.to_ne_bytes());
        m.extend((REQUEST | flags).to_ne_bytes());
        m.extend(self.seq.to_ne_bytes());
        m.extend([0; 4]); // from this socket, by its own number
        m.extend(body);
        if unsafe { send(self.fd.as_raw_fd(), m.as_ptr() as *const c_void, m.len(), 0) } < 0 { return Err(io::Error::last_os_error()); }
        let bad = || io::Error::new(io::ErrorKind::InvalidData, "an answer of the kernel's cut short");
        let mut b = vec![0u8; 65536];
        loop {
            let n = unsafe { recv(self.fd.as_raw_fd(), b.as_mut_ptr() as *mut c_void, b.len(), 0) };
            if n < 0 {
                let e = io::Error::last_os_error();
                if e.kind() == io::ErrorKind::Interrupted { continue; }
                return Err(e);
            }
            if n == 0 { return Err(bad()); }
            let mut rest = &b[..n as usize];
            while !rest.is_empty() {
                let len = at::<4>(rest, 0).map(u32::from_ne_bytes).ok_or_else(bad)? as usize;
                let kind = at::<2>(rest, 4).map(u16::from_ne_bytes).ok_or_else(bad)?;
                let seq = at::<4>(rest, 8).map(u32::from_ne_bytes).ok_or_else(bad)?;
                let body = rest.get(HEAD..len).ok_or_else(bad)?;
                if seq == self.seq {
                    match kind {
                        // both end with the kernel's word, 0 or an errno below it
                        NLMSG_ERROR | NLMSG_DONE => return match at::<4>(body, 0).map_or(0, i32::from_ne_bytes) {
                            e if e < 0 => Err(io::Error::from_raw_os_error(-e)),
                            _ => Ok(()),
                        },
                        _ => each(body),
                    }
                }
                rest = &rest[padded(len).min(rest.len())..];
            }
        }
    }
}

/// Every rule of one IP version, in the kernel's order.
pub fn rules(v6: bool) -> io::Result<Vec<Rule>> {
    let mut all = vec![];
    let mut head = [0u8; RULE_HEAD];
    head[0] = family(v6);
    Netlink::open()?.ask(RTM_GETRULE, DUMP, &head, |b| {
        if b.len() >= RULE_HEAD { all.push(Rule { pref: priority(b), bytes: b.to_vec() }); }
    })?;
    Ok(all)
}
/// One rule out, the one these bytes are.
pub fn drop_rule(r: &Rule) -> io::Result<()> { Netlink::open()?.ask(RTM_DELRULE, ACK, &r.bytes, |_| ()) }
/// A rule in, as the kernel makes its own at boot: from all, look up `table`.
pub fn add_rule(v6: bool, pref: u32, table: u8) -> io::Result<()> {
    let mut b = vec![family(v6), 0, 0, 0, table, 0, 0, FR_ACT_TO_TBL, 0, 0, 0, 0];
    attribute(&mut b, FRA_PRIORITY, &pref.to_ne_bytes());
    attribute(&mut b, FRA_TABLE, &u32::from(table).to_ne_bytes());
    attribute(&mut b, FRA_PROTOCOL, &[RTPROT_KERNEL]);
    Netlink::open()?.ask(RTM_NEWRULE, ACK | CREATE_NEW, &b, |_| ())
}
