//! The watchdogs Android's own processes feed. A watchdog device held open
//! by a process the stop takes, as Samsung's software watchdog,
//! /dev/watchdog1, is by system_server, panics the kernel once its timeout
//! passes unfed: the a53, 12-19, 100 s after each stop. The stop names each
//! such device before it stops anything, refuses when the base's busybox
//! has no watchdog applet, and once the device's holder has let it go
//! starts that applet on it, Linux's stock feeder, in a session of its own;
//! the start ends each with SIGTERM, on which the applet writes the magic
//! close, before the framework comes back to open the device again. No
//! device is named here: the holders and their services are read from the
//! phone, init's pid of each service and the parents of each holder.
use crate::{os, sys};
use std::time::{Duration, Instant};

fn parent(p: i32) -> Option<i32> {
    let st = std::fs::read_to_string(format!("/proc/{p}/stat")).ok()?;
    st.rsplit_once(')').and_then(|(_, r)| r.split_whitespace().nth(1)).and_then(|s| s.parse().ok())
}

/// Each watchdog device a process holds open, with that process.
fn holders() -> Vec<(String, i32)> {
    let mut out = vec![];
    for e in std::fs::read_dir("/proc").into_iter().flatten().flatten() {
        let Ok(pid) = e.file_name().to_string_lossy().parse::<i32>() else { continue };
        for f in std::fs::read_dir(format!("/proc/{pid}/fd")).into_iter().flatten().flatten() {
            let Ok(l) = std::fs::read_link(f.path()) else { continue };
            let l = l.to_string_lossy().into_owned();
            if l.starts_with("/dev/watchdog") && !out.contains(&(l.clone(), pid)) { out.push((l, pid)); }
        }
    }
    out
}

/// The devices a stop of `plan` would leave unfed: each held by a process
/// that is one of its services or descends from one.
pub fn orphaned(plan: &[String]) -> Vec<String> {
    let pids: Vec<i32> = plan.iter().filter_map(|s| sys::prop(&format!("init.svc_debug_pid.{s}")).and_then(|v| v.parse().ok())).collect();
    let mut devs: Vec<String> = vec![];
    for (d, mut p) in holders() {
        for _ in 0..32 {
            if pids.contains(&p) { if !devs.contains(&d) { devs.push(d.clone()); } break; }
            match parent(p) { Some(q) if q > 1 => p = q, _ => break }
        }
    }
    devs
}

/// Whether the base's busybox has the watchdog applet.
pub fn applet() -> bool {
    std::process::Command::new(os::bin("busybox")).arg("--list").output()
        .map(|o| String::from_utf8_lossy(&o.stdout).lines().any(|l| l == "watchdog")).unwrap_or(false)
}

/// busybox watchdog on `dev` once nothing holds it, up to 30 s; its pid
/// once it holds the device itself.
pub fn feed(dev: &str) -> Option<i32> {
    let t = Instant::now();
    while holders().iter().any(|(d, _)| d == dev) {
        if t.elapsed() > Duration::from_secs(30) { return None; }
        std::thread::sleep(Duration::from_millis(200));
    }
    use std::os::unix::process::CommandExt;
    let null = || std::process::Stdio::null();
    let mut c = std::process::Command::new(os::bin("busybox"));
    c.args(["watchdog", "-F", dev]).stdin(null()).stdout(null()).stderr(null());
    // SAFETY: setsid alone, between fork and exec
    unsafe { c.pre_exec(|| { let _ = sys::new_session(); Ok(()) }); }
    let pid = c.spawn().ok()?.id() as i32;
    let t = Instant::now();
    while t.elapsed() < Duration::from_secs(5) {
        if holders().contains(&(dev.to_string(), pid)) { return Some(pid); }
        std::thread::sleep(Duration::from_millis(100));
    }
    None
}

/// Each feeder ended by SIGTERM, the applet's magic close, and waited for,
/// up to 5 s; a pid no longer busybox's watchdog is left alone.
pub fn release(pids: &[i32]) -> Vec<i32> {
    let bb = os::bin("busybox");
    let ours = |p: i32| {
        let exe = std::fs::read_link(format!("/proc/{p}/exe")).map(|x| x.to_string_lossy().into_owned()).unwrap_or_default();
        let cmd = std::fs::read(format!("/proc/{p}/cmdline")).unwrap_or_default();
        exe == bb && cmd.split(|b| *b == 0).nth(1) == Some(b"watchdog".as_slice())
    };
    let mut left = vec![];
    for &p in pids {
        if !ours(p) { continue; }
        let _ = sys::send_signal(p, 15);
        let t = Instant::now();
        while ours(p) && t.elapsed() < Duration::from_secs(5) { std::thread::sleep(Duration::from_millis(100)); }
        if ours(p) { left.push(p); }
    }
    left
}
