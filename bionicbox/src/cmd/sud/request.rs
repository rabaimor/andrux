//! A stand-in's request, read whole and checked: who asks, by the kernel's own
//! word, and for which program.
//!
//! Its form, standin/mod.rs's: KIND and the length of what follows, each ended
//! by a zero byte; then NAME, a field a word, NAME=VALUE, an empty word, and
//! the program's words, each ended so. A field not known is passed over, so an
//! older sud serves a newer stand-in. Beside its first bytes come the open
//! files, 0, 1, 2, the folder, with a terminal, field TTY, the terminal, and
//! with field STATUS the sender's own /proc/PID/status; and the sender's pid,
//! real uid and real gid as SCM_CREDENTIALS. The length, since a socket hands
//! on a long request in parts, and a command cut short would run as another
//! one.
use super::ptrace::Ids;
use super::KIND;
use crate::os;
use crate::sys;
use std::ffi::OsString;
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::os::unix::ffi::OsStringExt;
use std::os::unix::fs::{FileExt, MetadataExt, PermissionsExt};
use std::os::unix::net::UnixStream;

pub struct Request {
    pub name: String,
    /// The program's own file, usr/lib/sud/<name>.
    pub path: String,
    pub ids: Ids,
    pub term: String,
    pub umask: u32,
    /// 0, 1 and 2, and the folder.
    pub files: [OwnedFd; 4],
    /// The terminal the program gets, and whether it starts in front there.
    pub tty: Option<(OwnedFd, bool)>,
    pub words: Vec<OsString>,
}

/// More than any program's words may take, the kernel's limit being less.
const MOST: usize = 8 << 20;

/// The request whole: its body, its files, and its sender, one process.
fn whole(c: &UnixStream) -> Result<(Vec<u8>, Vec<OwnedFd>, sys::Cred), String> {
    let mut part = vec![0u8; 65536];
    let mut next = |files: &mut Vec<OwnedFd>| -> Result<(Vec<u8>, sys::Cred), String> {
        let (n, fds, cred) = sys::recv_with_fds(c.as_raw_fd(), &mut part, 6).map_err(|e| format!("no request: {e}"))?;
        files.extend(fds.into_iter().map(|f| unsafe { OwnedFd::from_raw_fd(f) }));
        if n == 0 { return Err("the request ended before its length".into()); }
        Ok((part[..n].to_vec(), cred.ok_or("no numbers came with the request")?))
    };
    let mut files = vec![];
    let (first, cred) = next(&mut files)?;
    let mut head = first.splitn(3, |b| *b == 0);
    if head.next() != Some(KIND.as_bytes()) { return Err("no request of this sud's kind: a sud and a su of two versions; as root: dinitctl restart sud".into()); }
    let len = head.next().and_then(|w| std::str::from_utf8(w).ok()?.parse::<usize>().ok());
    let (Some(len), Some(body)) = (len.filter(|n| *n <= MOST), head.next()) else { return Err("a request with no length sud can take".into()) };
    let mut body = body.to_vec();
    while body.len() < len {
        let (more, by) = next(&mut vec![])?;
        if by.0 != cred.0 { return Err(format!("the request came from pid {} and from {}", cred.0, by.0)); }
        body.extend_from_slice(&more);
    }
    body.truncate(len);
    Ok((body, files, cred))
}

/// The caller's groups where the kernel keeps none with a socket, Linux
/// before 4.13: in its own status file, which it sent open. An open one stays
/// its opener's, so no later process of the same number answers for it; the
/// kernel's numbers of the one under /proc show it to be no other file of the
/// caller's choosing; and its text is the kernel's, made as it is read, once
/// and whole, from its start whatever the caller does with it meanwhile.
fn groups_by_status(own: Option<OwnedFd>, pid: i32) -> Result<Vec<u32>, String> {
    let own = std::fs::File::from(own.ok_or("a kernel before 4.13, and no status file came with the request: a sud and a su of two versions; as root: dinitctl restart sud")?);
    let place = |m: std::fs::Metadata| (m.dev(), m.ino());
    let not = |e: std::io::Error| format!("the caller's status file can't be read: {e}");
    if place(own.metadata().map_err(not)?) != place(std::fs::metadata(os::sysp(&format!("/proc/{pid}/status"))).map_err(not)?) {
        return Err(format!("the file sent for the caller's groups is not its own /proc/{pid}/status"));
    }
    let mut text = vec![0; 1 << 20];
    let n = own.read_at(&mut text, 0).map_err(not)?;
    String::from_utf8_lossy(&text[..n]).lines().find_map(|l| l.strip_prefix("Groups:"))
        .and_then(|g| g.split_whitespace().map(|w| w.parse().ok()).collect()).ok_or("the caller's status file names no groups".into())
}

pub fn read(c: &UnixStream) -> Result<Request, String> {
    let fd = c.as_raw_fd();
    sys::pass_creds(fd).map_err(|e| format!("the caller's numbers can't be taken: {e}"))?;
    let (body, files, (spid, ruid, rgid)) = whole(c)?;
    // the last word's zero byte leaves an empty one after it
    let mut words = body.strip_suffix(&[0]).ok_or("a request that ends inside a word")?.split(|b| *b == 0).map(|w| w.to_vec());
    let name = String::from_utf8_lossy(&words.next().unwrap_or_default()).into_owned();
    let (mut term, mut umask, mut front, mut status) = (String::new(), 0o022, None, false);
    for w in words.by_ref().take_while(|w| !w.is_empty()) {
        let w = String::from_utf8_lossy(&w).into_owned();
        match w.split_once('=') {
            Some(("TERM", v)) if v.chars().all(|c| c.is_ascii_alphanumeric() || "-_.+".contains(c)) => term = v.to_string(),
            Some(("UMASK", v)) => umask = u32::from_str_radix(v, 8).unwrap_or(umask) & 0o777,
            Some(("TTY", v)) => front = Some(v == "front"),
            Some(("STATUS", _)) => status = true,
            _ => {}
        }
    }
    let words = words.map(OsString::from_vec).collect();
    let mut files = files.into_iter();
    let (Some(f0), Some(f1), Some(f2), Some(cwd)) = (files.next(), files.next(), files.next(), files.next()) else {
        return Err("a request comes with four open files: 0, 1, 2 and its folder".into());
    };
    let side = front.and_then(|_| files.next());
    let own = if status { files.next() } else { None };
    if side.is_some() != front.is_some() || own.is_some() != status || files.next().is_some() {
        return Err("a terminal and a status file come after the four open files, each with its field, TTY and STATUS".into());
    }
    let tty = side.zip(front);

    // the caller, as the kernel took it at its connect: its effective
    // numbers by SO_PEERCRED, its groups by SO_PEERGROUPS; its real ones as
    // it stated them in its request, the kernel's check on them. The two
    // come from one process: the request's sender is the connector, so a
    // socket handed to another process brings a refusal, and a pid seen in
    // no namespace of sud's, 0 to both, never counts as the same one.
    let (pid, puid, pgid) = sys::peer(fd).map_err(|e| format!("the caller can't be read: {e}"))?;
    if pid == 0 { return Err("the caller is in a pid namespace sud can't see".into()); }
    if spid != pid { return Err(format!("the request came from pid {spid}, not from {pid}, the process that connected")); }
    let groups = match sys::peer_groups(fd) {
        Err(e) if sys::no_such_option(&e) => groups_by_status(own, pid)?,
        r => r.map_err(|e| format!("the caller's groups can't be read: {e}"))?,
    };

    // the program: usr/lib/sud/<name>, by the kernel's own rule
    if !crate::users::plain_name(&name) { return Err(format!("'{name}' is no plain name")); }
    let path = os::lib(&format!("sud/{name}"));
    let m = std::fs::metadata(&path).map_err(|_| format!("{name} is no program sud starts: {path} is not there"))?;
    let mode = m.permissions().mode();
    if !m.is_file() || m.uid() != 0 || mode & 0o6000 == 0 || mode & 0o111 == 0 {
        return Err(format!("{name} is no program sud starts: {path} is not root's with the setuid or setgid bit"));
    }
    let ids = Ids {
        ruid,
        euid: if mode & 0o4000 != 0 { 0 } else { puid },
        rgid,
        egid: if mode & 0o2000 != 0 { m.gid() } else { pgid },
        groups,
    };
    Ok(Request { name, path, ids, term, umask, files: [f0, f1, f2, cwd], tty, words })
}
