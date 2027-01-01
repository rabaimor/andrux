//! initrc --check: whether this phone lets the system do what it rests on,
//! tried on the phone itself, never looked up in a list of phones. The
//! installer runs it before its first step, and anyone may by hand.
//!
//! It makes one folder beside the root, <root>.check, with a copy of this
//! program and a file only root may read, and takes it away again. From it:
//! root starts a program that lies on /data, as dinit and every service do;
//! and a program with the ids sud gives su, the caller's real uid and root's
//! effective one, opens root's file, becomes the user whole and starts
//! another program, as su does. The same once more with the kernel giving the
//! ids, by the setuid mark of a second copy: in a view of the mounts of its own,
//! where the folder is mounted onto itself as initrc mounts the root. What the
//! kernel or a maker's guard in it does to them is the answer: let through,
//! refused, or killed.
//!
//! Contract: initrc --check, as root. It ends 0 when all of it holds, 3 when
//! the system would start but a part of it can't work, 1 when it can't run
//! here at all, each said in a line with what to do first. Proven in Google's
//! emulator from Android 7 on; the guard's side only on a phone that has it.
use super::{ctx, say};
use crate::{os, sys};

/// The oldest Android the packages are built for: build.sh's API.
const OLDEST: (u32, &str) = (24, "7.0");
/// What /data must have free, in MB: the base is about 30, packages follow.
const ROOM: u64 = 200;
/// Any user that is not root: Android's shell, there on every phone.
const SOMEONE: u32 = 2000;
const HOLDS: i32 = 40;
const REFUSED: i32 = 41;
const NO_START: i32 = 42;
const NO_MOUNT: i32 = 43;

/// The started side, a word only this file gives: su's own way through.
pub(super) fn tried(word: &str, file: &str) -> i32 {
    if word == "--tried-start" { return HOLDS; }
    if std::fs::File::open(file).is_err() { return REFUSED; }
    if sys::set_resgid(SOMEONE, SOMEONE, SOMEONE).is_err() || sys::set_resuid(SOMEONE, SOMEONE, SOMEONE).is_err() { return NO_START; }
    let me = file.replace("/root-only", "/bionicbox");
    let words: Vec<std::ffi::OsString> = ["bionicbox", "initrc", "--tried-start", file].iter().map(|w| w.into()).collect();
    sys::exec(&me, &words, &[]);
    NO_START
}

/// One start of the copy, in a group of its own, since a guard ends a whole
/// one: its exit code, or the signal that ended it.
fn start(dir: &str, as_su: bool) -> Result<i32, i32> {
    let (prog, file) = (format!("{dir}/bionicbox"), format!("{dir}/root-only"));
    let words: Vec<std::ffi::OsString> = ["bionicbox", "initrc", if as_su { "--tried-su" } else { "--tried-start" }, &file].iter().map(|w| w.into()).collect();
    match sys::do_fork() {
        Ok(0) => {
            let _ = sys::new_group();
            if as_su {
                // the program holds full root until here, as sud's child does
                // until its exec stop; from now on it is what su is
                let ok = sys::set_groups(&[]).is_ok() && sys::set_resgid(SOMEONE, 0, 0).is_ok() && sys::set_resuid(SOMEONE, 0, 0).is_ok();
                sys::exit_now(if ok { tried("--tried-su", &file) } else { NO_START });
            }
            sys::exec(&prog, &words, &[]);
            sys::exit_now(NO_START)
        }
        Ok(p) => ended(p),
        Err(_) => Ok(NO_START),
    }
}

/// A user's start of the marked copy, the kernel giving it root's effective
/// uid; the mount is this child's own and ends with it.
fn start_marked(dir: &str) -> Result<i32, i32> {
    let (prog, file) = (format!("{dir}/marked"), format!("{dir}/root-only"));
    let words: Vec<std::ffi::OsString> = ["bionicbox", "initrc", "--tried-su", &file].iter().map(|w| w.into()).collect();
    match sys::do_fork() {
        Ok(0) => {
            let _ = sys::new_group();
            if let Err(e) = sys::own_view().and_then(|_| os::self_mount(dir)) {
                eprintln!("[!] {dir} could not be mounted onto itself: {e}, in SELinux context {}", ctx());
                sys::exit_now(NO_MOUNT);
            }
            let user = sys::set_groups(&[]).is_ok() && sys::set_resgid(SOMEONE, SOMEONE, SOMEONE).is_ok() && sys::set_resuid(SOMEONE, SOMEONE, SOMEONE).is_ok();
            if user { sys::exec(&prog, &words, &[]); }
            sys::exit_now(NO_START)
        }
        Ok(p) => ended(p),
        Err(_) => Ok(NO_START),
    }
}

/// A child's end: its exit code, or the signal that ended it.
fn ended(p: i32) -> Result<i32, i32> {
    match sys::wait(p, 0) {
        Ok((_, st)) if st & 0x7f != 0 => Err(st & 0x7f),
        Ok((_, st)) => Ok((st >> 8) & 0xff),
        Err(_) => Ok(NO_START),
    }
}

fn made(dir: &str) -> std::io::Result<()> {
    os::mkdir_mode(dir, 0o755)?;
    std::fs::copy("/proc/self/exe", format!("{dir}/bionicbox"))?;
    os::chmod(&format!("{dir}/bionicbox"), "0755")?;
    std::fs::copy("/proc/self/exe", format!("{dir}/marked"))?;
    os::chmod(&format!("{dir}/marked"), "4755")?;
    std::fs::write(format!("{dir}/root-only"), "")?;
    os::chmod(&format!("{dir}/root-only"), "0600")
}
fn gone(dir: &str) {
    for f in ["bionicbox", "marked", "root-only"] { let _ = std::fs::remove_file(format!("{dir}/{f}")); }
    let _ = std::fs::remove_dir(dir);
}

pub(super) fn check() -> i32 {
    if os::me() != Some(0) { eprintln!("[-] initrc: --check is root's: start it from a root shell; nothing was tried"); return 1; }
    let sdk = os::prop("ro.build.version.sdk").unwrap_or_default();
    let name = os::prop("ro.build.version.release").unwrap_or_default();
    if sdk.parse::<u32>().map_or(false, |n| n < OLDEST.0) {
        eprintln!("[-] this phone has Android {name}; the oldest these packages run on is Android {}: a newer Android for it, its maker's or another, comes first", OLDEST.1);
        return 1;
    }
    say(&format!("[+] Android {name}"));
    let r = os::root();
    let over = r.rsplit_once('/').map_or("/", |x| if x.0.is_empty() { "/" } else { x.0 });
    match sys::free_mb(over) {
        Ok(n) if n < ROOM => {
            eprintln!("[-] {over} has {n} MB free, and the system wants {ROOM} to start with: make room first");
            return 1;
        }
        Ok(n) => say(&format!("[+] {n} MB free on {over}")),
        Err(e) => say(&format!("[!] how much is free on {over} could not be read: {e}")),
    }
    let dir = format!("{r}.check");
    gone(&dir);
    if let Err(e) = made(&dir) {
        gone(&dir);
        eprintln!("[-] {dir} could not be made and filled: {e}, in SELinux context {}: this root can't write where the system goes, so its root app has to allow that first", ctx());
        return 1;
    }
    let (root, su, marked) = (start(&dir, false), start(&dir, true), start_marked(&dir));
    gone(&dir);
    if root != Ok(HOLDS) {
        eprintln!("[-] a program on /data, started by root, {}, in SELinux context {}: nothing of the system could run", how(root), ctx());
        eprintln!("    first: a root app whose root may run programs from /data; docs/phones.md names what is known");
        return 1;
    }
    say("[+] root runs programs from /data");
    if su != Ok(HOLDS) {
        eprintln!("[!] a program with root's rights that a user started, as su, passwd and doas are, {}", how(su));
        let maker = os::prop("ro.product.manufacturer").unwrap_or_default();
        let whose = if maker.eq_ignore_ascii_case("samsung") { "Samsung's DEFEX, a guard in its kernels," } else { "a guard in this phone's kernel" };
        eprintln!("    {whose} does that. The system would start, but no user could go up to root or change a password.");
        eprintln!("    first: a root app that tells the guard to let its own programs through; docs/phones.md names what is known");
        return 3;
    }
    say("[+] a user's su, passwd and doas can work");
    // sud starts them either way, for who adds it, so this one holds nothing up
    if marked == Ok(HOLDS) {
        say("[+] and by the kernel alone, from a mount of the system's own");
    } else {
        say(&format!("[!] by the kernel alone, from a mount of the system's own, such a program {}: here they go by the package sud, {} and the rest", how(marked), os::lib("sud/su")));
    }
    0
}

fn how(r: Result<i32, i32>) -> String {
    match r {
        Err(s) => format!("was killed by signal {s}"),
        Ok(REFUSED) => "was refused root's own file".into(),
        Ok(NO_START) => "was not let start".into(),
        Ok(NO_MOUNT) => "had no such mount to start from".into(),
        Ok(n) => format!("ended with {n}"),
    }
}
