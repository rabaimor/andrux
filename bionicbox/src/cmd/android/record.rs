//! The stop's record, run/android/stopped: this boot's id, the timer's
//! process or none, its start, each watchdog feeder's process as a line
//! feed PID, then each service the stop took, in its order; beside it
//! zygote's environment. A
//! record of another boot is stale: that boot's stop ended with it. And the
//! timer: a process of its own that starts Android again once its minutes
//! are up, unless the record is gone or names another timer by then.
use super::{name, say};
use crate::sys::lock::Lock;
use crate::{os, sys};

pub struct Record { pub timer: Option<i32>, pub since: u64, pub feeders: Vec<i32>, pub stopped: Vec<String> }

pub fn path() -> String { os::run("android/stopped") }
fn boot_id() -> String { std::fs::read_to_string(os::sysp("/proc/sys/kernel/random/boot_id")).unwrap_or_default().trim().to_string() }
pub fn now() -> u64 { std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0) }

/// This boot's record, if a stop of this boot made one.
pub fn read() -> Option<Record> {
    let t = std::fs::read_to_string(path()).ok()?;
    let mut l = t.lines();
    if l.next()?.strip_prefix("boot ")? != boot_id() || boot_id().is_empty() { return None; }
    let timer = l.next()?.strip_prefix("timer ")?.parse::<i32>().ok().filter(|p| *p > 0);
    let since = l.next()?.strip_prefix("since ")?.parse::<u64>().ok()?;
    let (mut feeders, mut stopped) = (vec![], vec![]);
    for s in l {
        match s.strip_prefix("feed ").and_then(|p| p.parse::<i32>().ok()) { Some(p) => feeders.push(p), None => stopped.push(s.to_string()) }
    }
    Some(Record { timer, since, feeders, stopped })
}
/// Written whole, by a rename, so no reader sees half of it.
pub fn write(r: &Record) -> std::io::Result<()> {
    let p = path();
    if let Some(d) = std::path::Path::new(&p).parent() { std::fs::create_dir_all(d)?; }
    let mut t = format!("boot {}\ntimer {}\nsince {}\n", boot_id(), r.timer.unwrap_or(0), r.since);
    for p in &r.feeders { t.push_str(&format!("feed {p}\n")); }
    for s in &r.stopped { t.push_str(s); t.push('\n'); }
    let tmp = format!("{p}.new");
    std::fs::write(&tmp, t)?;
    std::fs::rename(&tmp, &p)
}
pub fn remove() { let _ = std::fs::remove_file(path()); let _ = std::fs::remove_file(os::run("android/environ")); }

/// One stop or start at a time, from before the record is read to the end of
/// this process: two at once would each take and record what they find, and
/// both feed the watchdog. The second waits, so the timer never loses its
/// start to a stop that came in its last second. None, and said, when the
/// lock itself can't be had, which must not keep Android from coming back.
pub fn alone() -> Option<Lock> {
    let had = (|| {
        let p = os::run("android/lock");
        if let Some(d) = std::path::Path::new(&p).parent() { std::fs::create_dir_all(d)?; }
        let l = Lock::open(&p)?;
        if !l.take()? {
            say(&format!("[*] another stop or start is at work, process {}: this one goes on after it", l.holder()));
            l.wait()?;
        }
        Ok(l)
    })();
    had.map_err(|e: std::io::Error| say(&format!("[!] no lock against another stop or start at the same time: {e}"))).ok()
}

/// zygote's environment kept beside the record before zygote stops, for the
/// door, which hands every session Android's own variables from it.
pub fn keep_environ() -> bool {
    use std::os::unix::fs::PermissionsExt;
    let p = os::run("android/environ");
    crate::environ::of_zygote().map_or(false, |e| std::fs::write(&p, e).is_ok() && std::fs::set_permissions(&p, std::fs::Permissions::from_mode(0o600)).is_ok())
}
/// What was kept, while the stop that kept it lasts.
pub fn kept_environ() -> Option<Vec<u8>> { read().and_then(|_| std::fs::read(os::run("android/environ")).ok()) }

/// The state, for the command with no word.
pub fn state() -> i32 {
    if let Ok(l) = std::fs::read_to_string(os::run("android/last")) { say(&format!("[*] last: {}", l.trim())); }
    match read() {
        None => say("[*] Android runs as it booted: no stop of this boot on record"),
        Some(r) => {
            say(&format!("[*] Android stopped {} minutes ago: {} services, {}", (now().saturating_sub(r.since)) / 60, r.stopped.len(), path()));
            match r.timer {
                Some(p) => say(&format!("[*] it comes back by itself: the timer is process {p}; stop --stay ends it")),
                None => say("[*] it stays stopped until: start"),
            }
        }
    }
    0
}

/// A timer of `minutes`, in a process of its own; its pid.
pub fn timer(minutes: u64) -> Option<i32> {
    match sys::do_fork() {
        Ok(0) => {
            let _ = sys::new_session();
            let _ = os::spare_me();
            if let Ok(f) = std::fs::OpenOptions::new().read(true).write(true).open("/dev/null") {
                use std::os::fd::AsRawFd;
                for fd in 0..3 { sys::dup_onto(f.as_raw_fd(), fd); }
            }
            let me = std::process::id() as i32;
            let end = now() + minutes * 60;
            while now() < end {
                std::thread::sleep(std::time::Duration::from_secs(1));
                if read().and_then(|r| r.timer) != Some(me) { sys::exit_now(0); }
            }
            let _one = alone();
            if read().and_then(|r| r.timer) != Some(me) { sys::exit_now(0); }
            kmsg(&format!("{}: {minutes} minutes up, Android started again by its timer", name()));
            let code = super::start::back(&format!("by its timer after {minutes} minutes"));
            kmsg(&format!("{}: the timer's start ended {code}", name()));
            sys::exit_now(code)
        }
        Ok(p) => Some(p),
        Err(_) => None,
    }
}
/// The last start's outcome, in run beside the record, a timer's or one by
/// hand: the kernel's log reached back only 60 s on the a53, 12-19,
/// overwritten by a root hook's lines, so a line there alone may be gone
/// before anyone reads it.
pub fn note(how: &str, code: i32) { let _ = std::fs::write(os::run("android/last"), format!("Android started again {how}, at {}, its start ending {code}\n", clock())); }
fn clock() -> String { let t = now() % 86400; format!("{:02}:{:02} UTC", t / 3600, t % 3600 / 60) }
/// One line into the kernel's log, where a timer with no terminal is read.
pub fn kmsg(s: &str) { let _ = std::fs::OpenOptions::new().write(true).open("/dev/kmsg").and_then(|mut f| { use std::io::Write; f.write_all(format!("<5>{s}\n").as_bytes()) }); }
