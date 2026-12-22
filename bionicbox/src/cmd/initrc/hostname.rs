//! The kernel's name for the machine, from etc/hostname, set at a new boot as
//! every Linux's boot sets it. Android's init names each phone localhost, once
//! in a boot, in its stage `on boot` (init.rc, Android 7 to 16), and that comes
//! after a root solution's early hook, which starts this system: a name set
//! by then would last some seconds. So while Android still boots, a process
//! of its own looks for init's word twice a second, sets the name again after
//! it and ends; with no such word it ends as Android's boot does.
use super::say;
use crate::{os, sys};
use std::os::fd::AsRawFd;

/// What Android's init writes, and etc/hostname as shipped.
const ANDROIDS: &str = "localhost";

fn now(kernel: &str) -> String { std::fs::read_to_string(kernel).unwrap_or_default().trim_end().to_string() }
fn booted() -> bool { os::prop("sys.boot_completed").as_deref() == Some("1") }

pub(super) fn set() {
    let (f, k) = (os::etc("hostname"), os::sysp("/proc/sys/kernel/hostname"));
    let t = std::fs::read_to_string(&f).unwrap_or_default();
    // the file's first line that is no comment
    let Some(name) = t.lines().map(str::trim).find(|l| !l.is_empty() && !l.starts_with('#')) else { return };
    if now(&k) != name {
        if let Err(e) = std::fs::write(&k, name) { return say(&format!("[!] {f}'s name, {name}, could not be set: {e}")); }
        say(&format!("[+] the machine's name, by {f}: {name}"));
    }
    if name == ANDROIDS || booted() { return; }
    match sys::do_fork() {
        Ok(0) => { again(&k, name); sys::exit_now(0) }
        Ok(p) => say(&format!("[*] Android's init will still name it localhost in this boot: process {p} waits for that, sets {name} again and ends")),
        Err(e) => say(&format!("[!] Android's init will still name it localhost in this boot, and no process could wait for that: {e}")),
    }
}

/// The process's work, with nothing of the caller's held: neither its files,
/// whose end a hook may wait for, nor its folder. Ten minutes at most, for
/// an Android that never comes up. A name that is not init's is its owner's.
fn again(kernel: &str, name: &str) {
    let _ = sys::new_session();
    let _ = std::env::set_current_dir("/");
    if let Ok(null) = std::fs::OpenOptions::new().read(true).write(true).open("/dev/null") { for fd in 0..3 { sys::dup_onto(null.as_raw_fd(), fd); } }
    for _ in 0..1200 {
        let last = booted();
        if now(kernel) == ANDROIDS { let _ = std::fs::write(kernel, name); return; }
        if last { return; }
        os::nap(500);
    }
}
