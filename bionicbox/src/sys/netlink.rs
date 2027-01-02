//! The kernel's routing rules by rtnetlink(7), what ip rule shows and sets:
//! all read, one taken out by the very bytes the kernel gave for it, as
//! netd's own flush does, so of eight alike but for a user's range the right
//! one goes, and one put in; an interface's IPv4 addresses, taken out the
//! same way; and a table's IPv4 default route, put into main as the kernel
//! gave it. Each request is answered before the next.
use super::c;
use std::io;
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::os::raw::{c_int, c_void};

extern "C" {
    fn socket(domain: c_int, kind: c_int, protocol: c_int) -> c_int;
    fn send(fd: c_int, buf: *const c_void, n: usize, flags: c_int) -> isize;
    fn recv(fd: c_int, buf: *mut c_void, n: usize, flags: c_int) -> isize;
}

/// A message's head, and a rule's behind it; the places the code below reads
/// and writes in them, and in an attribute, are held against C's here.
const HEAD: usize = c::size_nlmsghdr;
const RULE_HEAD: usize = c::size_fib_rule_hdr;
const _: () = assert!(HEAD == 16 && c::nlmsghdr_nlmsg_len == 0 && c::nlmsghdr_nlmsg_type == 4 && c::nlmsghdr_nlmsg_flags == 6
    && c::nlmsghdr_nlmsg_seq == 8 && c::nlmsghdr_nlmsg_pid == 12 && c::NLMSG_ALIGNTO == 4, "a message's head not as C has it");
const _: () = assert!(RULE_HEAD == 12 && c::fib_rule_hdr_family == 0 && c::fib_rule_hdr_table == 4 && c::fib_rule_hdr_action == 7, "a rule's head not as C has it");
const _: () = assert!(c::size_nlattr == 4 && c::nlattr_nla_len == 0 && c::nlattr_nla_type == 2 && c::NLA_ALIGNTO == 4, "an attribute not as C has it");

/// An address's head, its interface's number in it.
const ADDR_HEAD: usize = c::size_ifaddrmsg;
const _: () = assert!(ADDR_HEAD == 8 && c::ifaddrmsg_ifa_index == 4, "an address's head not as C has it");

/// A route's head.
const ROUTE_HEAD: usize = c::size_rtmsg;
const _: () = assert!(ROUTE_HEAD == 12 && c::rtmsg_rtm_dst_len == 1 && c::rtmsg_rtm_table == 4 && c::rtmsg_rtm_type == 7 && c::rtmsg_rtm_flags == 8, "a route's head not as C has it");

/// A rule as the kernel gave it, its priority read out of it, the interface
/// it is for, if it names one a packet leaves by, and, when it is the one
/// netd sends every packet by that chose no network, its table.
pub struct Rule { pub pref: u32, pub out: Option<String>, pub default: Option<u32>, bytes: Vec<u8> }

fn family(v6: bool) -> u8 { if v6 { c::AF_INET6 } else { c::AF_INET } }
fn at<const N: usize>(b: &[u8], i: usize) -> Option<[u8; N]> { b.get(i..i + N)?.try_into().ok() }
fn padded(n: usize) -> usize { (n + 3) & !3 }
fn attribute(to: &mut Vec<u8>, kind: u16, value: &[u8]) {
    to.extend(((4 + value.len()) as u16).to_ne_bytes());
    to.extend(kind.to_ne_bytes());
    to.extend(value);
    to.resize(padded(to.len()), 0);
}
/// The attributes of a message's body, each its kind and value, from `i` on.
fn attributes(body: &[u8], mut i: usize) -> impl Iterator<Item = (u16, &[u8])> {
    std::iter::from_fn(move || {
        let n = at::<2>(body, i).map(u16::from_ne_bytes)? as usize;
        let kind = at::<2>(body, i + 2).map(u16::from_ne_bytes)?;
        let value = body.get(i + 4..i + n)?;
        i += padded(n);
        Some((kind, value))
    })
}
/// The value of a rule's attribute of this kind.
fn value(rule: &[u8], wanted: u16) -> Option<&[u8]> { attributes(rule, RULE_HEAD).find(|(k, _)| *k == wanted).map(|(_, v)| v) }
fn word(v: &[u8]) -> Option<u32> { at::<4>(v, 0).map(u32::from_ne_bytes) }
/// Without FRA_PRIORITY it is 0.
fn priority(rule: &[u8]) -> u32 { value(rule, c::FRA_PRIORITY).and_then(|v| at::<4>(v, 0)).map_or(0, u32::from_ne_bytes) }
fn leaves_by(rule: &[u8]) -> Option<String> {
    let name = value(rule, c::FRA_OIFNAME)?;
    Some(String::from_utf8_lossy(name.split(|b| *b == 0).next()?).into_owned())
}

/// netd's rule for the default network, the same on every Android from 7 to
/// 16 but for its priority: no network in the packet's mark, 0 under the mask
/// 0xffff, and every user's (read in AOSP's RouteController).
fn default_network(rule: &[u8]) -> Option<u32> {
    let mark = value(rule, c::FRA_FWMARK).and_then(word).unwrap_or(0);
    let ours = rule[c::fib_rule_hdr_action] == c::FR_ACT_TO_TBL && mark == 0
        && value(rule, c::FRA_FWMASK).and_then(word) == Some(0xffff) && value(rule, c::FRA_UID_RANGE).is_none();
    if ours { value(rule, c::FRA_TABLE).and_then(word) } else { None }
}

struct Netlink { fd: OwnedFd, seq: u32 }

impl Netlink {
    fn open() -> io::Result<Netlink> {
        let fd = unsafe { socket(c::AF_NETLINK, c::SOCK_RAW | c::SOCK_CLOEXEC, c::NETLINK_ROUTE) };
        if fd < 0 { return Err(io::Error::last_os_error()); }
        Ok(Netlink { fd: unsafe { OwnedFd::from_raw_fd(fd) }, seq: 0 })
    }
    /// One request and its whole answer, each message's body handed to `each`.
    fn ask(&mut self, kind: u16, flags: u16, body: &[u8], mut each: impl FnMut(&[u8])) -> io::Result<()> {
        self.seq += 1;
        let mut m = Vec::with_capacity(HEAD + body.len());
        m.extend(((HEAD + body.len()) as u32).to_ne_bytes());
        m.extend(kind.to_ne_bytes());
        m.extend((c::NLM_F_REQUEST | flags).to_ne_bytes());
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
                        c::NLMSG_ERROR | c::NLMSG_DONE => return match at::<4>(body, 0).map_or(0, i32::from_ne_bytes) {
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
    Netlink::open()?.ask(c::RTM_GETRULE, c::NLM_F_DUMP, &head, |b| {
        if b.len() >= RULE_HEAD { all.push(Rule { pref: priority(b), out: leaves_by(b), default: default_network(b), bytes: b.to_vec() }); }
    })?;
    Ok(all)
}
/// One rule out, the one these bytes are.
pub fn drop_rule(r: &Rule) -> io::Result<()> { Netlink::open()?.ask(c::RTM_DELRULE, c::NLM_F_ACK, &r.bytes, |_| ()) }
/// Every IPv4 address of the interface of this number out, and with each the
/// route to its own network; how many went.
pub fn drop_ipv4(index: u32) -> io::Result<usize> {
    let mut all: Vec<Vec<u8>> = vec![];
    let mut head = [0u8; ADDR_HEAD];
    head[0] = c::AF_INET;
    let mut link = Netlink::open()?;
    link.ask(c::RTM_GETADDR, c::NLM_F_DUMP, &head, |b| {
        if at::<4>(b, c::ifaddrmsg_ifa_index).map(u32::from_ne_bytes) == Some(index) { all.push(b.to_vec()); }
    })?;
    for a in &all {
        match link.ask(c::RTM_DELADDR, c::NLM_F_ACK, a, |_| ()) {
            // a second one of the same network goes with the first
            Err(e) if e.raw_os_error() == Some(c::EADDRNOTAVAIL) => {}
            r => r?,
        }
    }
    Ok(all.len())
}
/// The IPv4 default route of `table` into main, as the kernel gave it but for
/// its table; whether one went. One over a dead link stays out, and one main
/// has already is left as it is.
pub fn default_to_main(table: u32) -> io::Result<bool> {
    let mut all: Vec<Vec<u8>> = vec![];
    let mut head = [0u8; ROUTE_HEAD];
    head[0] = c::AF_INET;
    let mut link = Netlink::open()?;
    link.ask(c::RTM_GETROUTE, c::NLM_F_DUMP, &head, |b| {
        let Some(flags) = at::<4>(b, c::rtmsg_rtm_flags).map(u32::from_ne_bytes) else { return };
        let its = attributes(b, ROUTE_HEAD).find(|(k, _)| *k == c::RTA_TABLE).and_then(|(_, v)| word(v));
        if b[c::rtmsg_rtm_dst_len] != 0 || b[c::rtmsg_rtm_type] != c::RTN_UNICAST || its != Some(table) || flags & (c::RTNH_F_DEAD | c::RTNH_F_LINKDOWN) != 0 { return; }
        let mut m = b[..ROUTE_HEAD].to_vec();
        m[c::rtmsg_rtm_table] = c::RT_TABLE_MAIN;
        for (kind, v) in attributes(b, ROUTE_HEAD).filter(|(k, _)| *k != c::RTA_TABLE) { attribute(&mut m, kind, v); }
        attribute(&mut m, c::RTA_TABLE, &u32::from(c::RT_TABLE_MAIN).to_ne_bytes());
        all.push(m);
    })?;
    let mut went = false;
    for m in &all {
        match link.ask(c::RTM_NEWROUTE, c::NLM_F_ACK | c::NLM_F_CREATE | c::NLM_F_EXCL, m, |_| ()) {
            Err(e) if e.raw_os_error() == Some(c::EEXIST) => {}
            r => { r?; went = true; }
        }
    }
    Ok(went)
}
/// A rule in, as the kernel makes its own at boot: from all, look up `table`.
pub fn add_rule(v6: bool, pref: u32, table: u8) -> io::Result<()> {
    let mut b = vec![family(v6), 0, 0, 0, table, 0, 0, c::FR_ACT_TO_TBL, 0, 0, 0, 0];
    attribute(&mut b, c::FRA_PRIORITY, &pref.to_ne_bytes());
    attribute(&mut b, c::FRA_TABLE, &u32::from(table).to_ne_bytes());
    attribute(&mut b, c::FRA_PROTOCOL, &[c::RTPROT_KERNEL]);
    Netlink::open()?.ask(c::RTM_NEWRULE, c::NLM_F_ACK | c::NLM_F_CREATE | c::NLM_F_EXCL, &b, |_| ())
}
