//! bionic's functions and the kernel's calls, declared by hand from the NDK's
//! headers: no crate; each number and each struct's form is those headers'
//! own, c below. Each wrapper gives an io::Error with errno. sock.rs
//! holds the unix socket's: its peer, its groups, open files and the
//! sender's numbers sent beside a message; tty.rs the terminal's; event.rs
//! the waiting, poll and held signals; notify.rs folders watched; lock.rs one
//! holder at a time; props.rs Android's properties; netlink.rs the routing
//! rules; bpf.rs a map's entry.
#![allow(non_camel_case_types)]

/// The kernel's and bionic's numbers by their C names, and C's structs' sizes
/// and fields' places, out of the NDK's headers for the processor this is
/// built for: numbers.c names them, build.sh reads them.
#[allow(dead_code, non_upper_case_globals)]
pub mod c {
    use std::os::raw::{c_int, c_long, c_short, c_uint, c_ulong};
    include!(env!("BBX_NUMBERS"));
}
/// A struct written here held against C's as it is compiled: its size, then
/// each field, where it stands and how wide it is, beside its name in c.
macro_rules! as_c {
    ($s:ty, $size:ident $(, $field:ident $at:ident)*) => {
        const _: () = assert!(std::mem::size_of::<$s>() == crate::sys::c::$size $(&& std::mem::offset_of!($s, $field) == crate::sys::c::$at.0
            && crate::sys::width(|s: &$s| &s.$field) == crate::sys::c::$at.1)*, "a struct not as C has it");
    };
}
/// How wide a struct's field is, for as_c.
pub(crate) const fn width<S, F>(_: fn(&S) -> &F) -> usize { std::mem::size_of::<F>() }
#[cfg(target_arch = "aarch64")]
pub(crate) use as_c;

#[cfg_attr(feature = "rig", allow(dead_code))]
pub mod bpf;
pub mod event;
pub mod lock;
#[cfg_attr(feature = "rig", allow(dead_code))]
pub mod netlink;
pub mod notify;
mod props;
mod sock;
pub mod tty;
#[cfg_attr(feature = "rig", allow(unused_imports))]
pub use props::*;
pub use sock::*;
pub use c::{O_PATH, SIGKILL, SIGTRAP, SIG_DFL, SIG_IGN};
use std::ffi::{CStr, CString, OsStr, OsString};
use std::io;
use std::os::unix::ffi::OsStrExt;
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
    fn getgid() -> gid_t;
    fn getpid() -> pid_t;
    fn getppid() -> pid_t;
    fn getpgrp() -> pid_t;
    fn setpgid(pid: pid_t, group: pid_t) -> c_int;
    fn prctl(option: c_int, ...) -> c_int;
    fn umask(mask: c::mode_t) -> c::mode_t;
    fn mount(src: *const c_char, tgt: *const c_char, fs: *const c_char, flags: c_ulong, data: *const c_void) -> c_int;
    fn unshare(flags: c_int) -> c_int;
    fn umount2(tgt: *const c_char, flags: c_int) -> c_int;
    fn setxattr(path: *const c_char, name: *const c_char, value: *const c_void, size: usize, flags: c_int) -> c_int;
    fn setsid() -> pid_t;
    fn fork() -> pid_t;
    fn waitpid(pid: pid_t, status: *mut c_int, options: c_int) -> pid_t;
    fn kill(pid: pid_t, sig: c_int) -> c_int;
    fn ptrace(req: c_int, ...) -> c_long;
    fn getpwnam(name: *const c_char) -> *const passwd;
    fn getpwuid(uid: uid_t) -> *const passwd;
    fn _exit(code: c_int) -> !;
    fn execve(path: *const c_char, argv: *const *const c_char, envp: *const *const c_char) -> c_int;
    fn fchdir(fd: c_int) -> c_int;
    fn dup2(old: c_int, new: c_int) -> c_int;
    fn signal(sig: c_int, handler: usize) -> usize;
    fn statvfs(path: *const c_char, buf: *mut c_void) -> c_int;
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
as_c!(passwd, size_passwd, pw_name passwd_pw_name, pw_passwd passwd_pw_passwd, pw_uid passwd_pw_uid, pw_gid passwd_pw_gid, pw_dir passwd_pw_dir, pw_shell passwd_pw_shell);

pub(crate) fn chk(r: c_int) -> io::Result<()> {
    if r == -1 { Err(io::Error::last_os_error()) } else { Ok(()) }
}
pub fn cs(s: &str) -> CString {
    CString::new(s).unwrap_or_else(|_| CString::new("?").unwrap())
}

pub fn setns_mnt(fd: c_int) -> io::Result<()> { chk(unsafe { setns(fd, c::CLONE_NEWNS) }) }
pub fn set_groups(g: &[gid_t]) -> io::Result<()> { chk(unsafe { setgroups(g.len(), g.as_ptr()) }) }
pub fn set_resuid(r: uid_t, e: uid_t, s: uid_t) -> io::Result<()> { chk(unsafe { setresuid(r, e, s) }) }
pub fn set_resgid(r: gid_t, e: gid_t, s: gid_t) -> io::Result<()> { chk(unsafe { setresgid(r, e, s) }) }
pub fn uid() -> uid_t { unsafe { getuid() } }
pub fn gid() -> gid_t { unsafe { getgid() } }
pub fn pid() -> pid_t { unsafe { getpid() } }
pub fn set_umask(m: u32) -> u32 { unsafe { umask(m as c::mode_t) as u32 } }
/// A tmpfs mounted with mount(8)'s options: the words every filesystem
/// shares become the call's flags, as mount(8) makes them, and only the
/// rest, tmpfs's own as mode= and size=, go to tmpfs, which refuses any
/// word it does not know (measured on the a53's 5.10, 12-19: nosuid among
/// tmpfs's options, EINVAL).
pub fn mount_tmpfs(tgt: &str, opts: &str) -> io::Result<()> {
    let (flags, own) = mount_words(opts);
    let (s, t, d) = (cs("tmpfs"), cs(tgt), cs(&own));
    chk(unsafe { mount(s.as_ptr(), t.as_ptr(), s.as_ptr(), flags, d.as_ptr() as *const c_void) })
}
/// mount(8)'s words split: the flags of the words all filesystems share, a
/// later word overriding an earlier one, and the filesystem's own words.
pub fn mount_words(opts: &str) -> (c_ulong, String) {
    let (mut f, mut own): (c_ulong, Vec<&str>) = (0, vec![]);
    for w in opts.split(',').filter(|w| !w.is_empty()) {
        match w {
            "defaults" | "rw" | "async" => f &= !(c::MS_RDONLY | c::MS_SYNCHRONOUS),
            "ro" => f |= c::MS_RDONLY,
            "nosuid" => f |= c::MS_NOSUID,
            "suid" => f &= !c::MS_NOSUID,
            "nodev" => f |= c::MS_NODEV,
            "dev" => f &= !c::MS_NODEV,
            "noexec" => f |= c::MS_NOEXEC,
            "exec" => f &= !c::MS_NOEXEC,
            "sync" => f |= c::MS_SYNCHRONOUS,
            "noatime" => f |= c::MS_NOATIME,
            "nodiratime" => f |= c::MS_NODIRATIME,
            "relatime" => f |= c::MS_RELATIME,
            "strictatime" => f |= c::MS_STRICTATIME,
            "lazytime" => f |= c::MS_LAZYTIME,
            _ => own.push(w),
        }
    }
    (f, own.join(","))
}
/// A folder onto itself, a mount of its own with the options of the one it is
/// on; what is mounted inside it comes along, so nothing there is hidden.
pub fn bind_itself(dir: &str) -> io::Result<()> {
    let d = cs(dir);
    chk(unsafe { mount(d.as_ptr(), d.as_ptr(), std::ptr::null(), c::MS_BIND | c::MS_REC, std::ptr::null()) })
}
/// The options of that one mount: with both flags in the call it can reach no other.
pub fn bind_options(dir: &str, opts: &str) -> io::Result<()> {
    let (n, d) = (cs("none"), cs(dir));
    chk(unsafe { mount(n.as_ptr(), d.as_ptr(), std::ptr::null(), c::MS_REMOUNT | c::MS_BIND | mount_words(opts).0, std::ptr::null()) })
}
/// A view of the mounts of this process's own: what it mounts from here on no
/// other process sees, and it is gone when the last one in it ends.
pub fn own_view() -> io::Result<()> {
    let (n, r) = (cs("none"), cs("/"));
    chk(unsafe { unshare(c::CLONE_NEWNS) })?;
    chk(unsafe { mount(n.as_ptr(), r.as_ptr(), std::ptr::null(), c::MS_REC | c::MS_PRIVATE, std::ptr::null()) })
}
pub fn unmount(tgt: &str) -> io::Result<()> { let t = cs(tgt); chk(unsafe { umount2(t.as_ptr(), 0) }) }
/// umount -l: MNT_DETACH.
pub fn detach(tgt: &str) -> io::Result<()> { let t = cs(tgt); chk(unsafe { umount2(t.as_ptr(), 2) }) }
pub fn set_label(path: &str, label: &str) -> io::Result<()> {
    let (p, n) = (cs(path), cs("security.selinux"));
    chk(unsafe { setxattr(p.as_ptr(), n.as_ptr(), label.as_ptr() as *const c_void, label.len(), 0) })
}
/// What a user may still write on a path's filesystem, in MB. C's struct is
/// read by its fields' own places and widths, 4 bytes or 8 by the processor.
pub fn free_mb(path: &str) -> io::Result<u64> {
    let mut b = [0u64; c::size_statvfs / 8 + 1];
    chk(unsafe { statvfs(cs(path).as_ptr(), b.as_mut_ptr() as *mut c_void) })?;
    let raw = unsafe { std::slice::from_raw_parts(b.as_ptr() as *const u8, c::size_statvfs) };
    let at = |(o, w): (usize, usize)| raw[o..o + w].iter().rev().fold(0u64, |n, x| n << 8 | *x as u64);
    Ok(at(c::statvfs_f_frsize).saturating_mul(at(c::statvfs_f_bavail)) >> 20)
}
pub fn new_session() -> io::Result<()> { chk(unsafe { setsid() }) }
pub fn parent() -> pid_t { unsafe { getppid() } }
pub fn group() -> pid_t { unsafe { getpgrp() } }
/// A group of its own for this process.
pub fn new_group() -> io::Result<()> { chk(unsafe { setpgid(0, 0) }) }
/// The signal the kernel sends this process when its parent ends, 0 for none.
pub fn at_parents_end(sig: c_int) -> io::Result<()> { chk(unsafe { prctl(c::PR_SET_PDEATHSIG, sig as c_ulong, 0 as c_ulong, 0 as c_ulong, 0 as c_ulong) }) }
/// No core of this process, whatever ends it.
pub fn no_core() { unsafe { prctl(c::PR_SET_DUMPABLE, 0 as c_ulong, 0 as c_ulong, 0 as c_ulong, 0 as c_ulong); } }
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
            if e.raw_os_error() == Some(c::EINTR) { continue; }
            return Err(e);
        }
        return Ok((r, st));
    }
}
pub fn send_signal(pid: pid_t, sig: c_int) -> io::Result<()> { chk(unsafe { kill(pid, sig) }) }
pub fn exit_now(code: i32) -> ! { unsafe { _exit(code) } }
pub fn set_signal(sig: c_int, h: usize) { unsafe { signal(sig, h); } }
/// Whether this process came with sig ignored; it stays so.
pub fn ignored(sig: c_int) -> bool {
    let was = unsafe { signal(sig, SIG_IGN) } == SIG_IGN;
    if !was { set_signal(sig, SIG_DFL); }
    was
}
pub fn change_dir_fd(fd: c_int) -> io::Result<()> { chk(unsafe { fchdir(fd) }) }
/// fd `old` copied onto `new`, which is closed first.
pub fn dup_onto(old: c_int, new: c_int) { unsafe { dup2(old, new); } }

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

/// execve with words and environment ready made, for a child just forked.
pub fn exec_ptrs(path: &CStr, argv: &[*const c_char], envp: &[*const c_char]) -> io::Error {
    unsafe { execve(path.as_ptr(), argv.as_ptr(), envp.as_ptr()) };
    io::Error::last_os_error()
}
/// Words as the kernel takes them, their own bytes; one with a zero byte in it is no word.
pub fn c_words<'a>(v: impl Iterator<Item = &'a OsStr>) -> io::Result<Vec<CString>> {
    v.map(|w| CString::new(w.as_bytes()).map_err(|_| io::Error::from_raw_os_error(c::EINVAL))).collect()
}
/// Their addresses, the list ended as execve wants it.
pub fn pointers(v: &[CString]) -> Vec<*const c_char> { v.iter().map(|s| s.as_ptr()).chain([std::ptr::null()]).collect() }
/// execve with the given words and environment, nothing else. A broken pipe
/// ends the new program again, as Linux has it: Rust's own start ignores that
/// signal, an exec hands it on so, and "yes | head" would never end.
pub fn exec(path: &str, argv: &[OsString], env: &[OsString]) -> io::Error {
    let (a, e) = match (c_words(argv.iter().map(|w| w.as_os_str())), c_words(env.iter().map(|w| w.as_os_str()))) {
        (Ok(a), Ok(e)) => (a, e),
        (Err(e), _) | (_, Err(e)) => return e,
    };
    set_signal(c::SIGPIPE, SIG_DFL);
    let e = exec_ptrs(&cs(path), &pointers(&a), &pointers(&e));
    set_signal(c::SIGPIPE, SIG_IGN);
    e
}
