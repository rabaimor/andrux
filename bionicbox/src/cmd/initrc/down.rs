//! initrc --phone-down: a restart of the phone, or its going off, heard as it
//! begins, so that dinit ends the services in order, as on any Linux. It is
//! the service phone-down's own process, root's, apart from everything else.
//! Android's init asks its own services alone and kills every other process 6
//! seconds later. Before its first signal, though, it writes the reason down
//! (read in Android 8 to 16): into /metadata/bootstat from 11 on, from 9 on as
//! a property it keeps in /data/property, in 8 into /data/misc/reboot. This
//! waits for these folders, woken by nothing but a property Android keeps.
//!
//! The reason's own file, written, is a restart: init writes it for nothing
//! else, and the next boot only reads and deletes it. Where Android has no
//! such file, 9 and 10, the word init acts on tells a restart from any other
//! property kept: sys.powerctl, which from Android 15 on can't be read any
//! more. Android 7 writes nothing down: there this waits for nothing, and the
//! services end by force (measured).
//!
//! Once dinit has ended them all, what is mounted inside the tree is taken off,
//! as at any Linux's shutdown: run, a RAM folder on /data, would keep init from
//! unmounting /data (measured on 16). The root's own mount, ram.rs's, goes last.
//!
//! Contract: 0 once dinit is being told, and where none of the folders is; 1
//! when not root, or when dinit could not be told, so that dinit starts it
//! again. What its rig proves: test/kernel-rig-restart.sh, 64 to 69.
use crate::os;
use crate::sys::{self, event::{self, IN, SIGTERM}, notify::{Folders, PLACED, WRITTEN}};
use std::io::Write;
use std::process::{Command, Stdio};

/// A line to the service's log, which ends with dinit: one that finds none is
/// dropped.
fn log(s: &str) { let _ = writeln!(std::io::stderr(), "phone-down: {s}"); }

/// Android's root; the kernel rig's build has a folder of the tree for it,
/// its file props with a line NAME=VALUE for each property.
#[cfg(not(feature = "kfault"))]
fn android() -> String { String::new() }
#[cfg(feature = "kfault")]
fn android() -> String { os::run("android") }
#[cfg(not(feature = "kfault"))]
fn word() -> String { os::prop("sys.powerctl").unwrap_or_default() }
#[cfg(feature = "kfault")]
fn word() -> String {
    std::fs::read_to_string(android() + "/props").unwrap_or_default().lines().find_map(|l| l.strip_prefix("sys.powerctl=").map(String::from)).unwrap_or_default()
}

/// The reason's own file: from Android 11 on, and in 8.
const REASON: [(&str, &str); 2] = [("/metadata/bootstat", "persist.sys.boot.reason"), ("/data/misc/reboot", "last_reboot_reason")];

/// Whether init's word ends every process: a restart of Android's userspace
/// alone does not, and a word init does not know does nothing.
fn ends_all(word: &str) -> bool {
    let mut w = word.split(',');
    matches!(w.next(), Some("reboot" | "shutdown" | "thermal-shutdown")) && w.next() != Some("userspace")
}

pub fn wait() -> i32 {
    if sys::uid() != 0 {
        eprintln!("[-] initrc: --phone-down as root only: dinit starts it, the service phone-down");
        return 1;
    }
    let at = android();
    let which = [("/metadata/bootstat", WRITTEN), ("/data/property", PLACED), ("/data/misc/reboot", WRITTEN)].map(|(p, what)| (format!("{at}{p}"), what));
    let folders = match Folders::watch(&which) {
        Ok(f) => f,
        Err(e) => { log(&format!("a restart can't be heard here, and will end the services by force: {e}")); return 0; }
    };
    log("waiting");
    let why = loop {
        let _ = event::wait_for([(folders.fd(), IN)]);
        if let Some(why) = heard(&folders.read_off()) { break why; }
    };
    log(&format!("the phone goes down, {why}: dinit ends the services"));
    match sys::do_fork() {
        Ok(0) => { end_all(); sys::exit_now(0) }
        Ok(_) => 0,
        Err(e) => { log(&format!("dinit could not be told: {e}")); 1 }
    }
}

/// Of what came in the folders, a restart's reason, when it was one.
fn heard(came: &[(u32, String)]) -> Option<String> {
    let written = REASON.iter().find(|(_, file)| came.iter().any(|(what, name)| what & WRITTEN != 0 && name == file));
    let word = word();
    if written.is_none() && !ends_all(&word) { return None; }
    let why = written.and_then(|(folder, file)| std::fs::read_to_string(format!("{}{folder}/{file}", android())).ok()).unwrap_or(word);
    Some(why.trim().to_string())
}

/// In a process of its own, which outlives the service: dinit told, its end
/// waited for, then the tree's mounts taken off. dinit ends a service by a
/// signal to its group, and Android 16's init sends one to every group it
/// doesn't know: neither may end this process, nor dinitctl, which keeps what
/// is ignored.
fn end_all() {
    let _ = sys::new_session();
    sys::set_signal(SIGTERM, sys::SIG_IGN);
    // it returns once dinit has closed its socket, every service ended
    match Command::new(os::bin("dinitctl")).arg("shutdown").stdin(Stdio::null()).stdout(Stdio::null()).status() {
        Ok(s) if s.success() => {}
        Ok(s) => return log(&format!("dinit did not end the services, {s}: what is mounted stays")),
        Err(e) => return log(&format!("dinit could not be told: {e}")),
    }
    let (inside, all) = (os::root() + "/", std::fs::read_to_string(os::sysp("/proc/self/mountinfo")).unwrap_or_default());
    // the last mounted first; a name's space is \040 there
    for p in all.lines().rev().filter_map(|l| l.split(' ').nth(4)).map(|p| p.replace("\\040", " ")).filter(|p| p.starts_with(&inside)) {
        if let Err(e) = os::detach(&p) { log(&format!("{p} could not be taken off: {e}")); }
    }
    let r = os::root();
    if os::self_mounted(&r) {
        if let Err(e) = os::detach(&r) { log(&format!("{r}'s own mount could not be taken off: {e}")); }
    }
}
