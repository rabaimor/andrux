//! The watchdogs Android's own processes feed. A watchdog device held open
//! by a process the stop takes, as Samsung's software watchdog,
//! /dev/watchdog1, is by system_server, panics the kernel once its timeout
//! passes unfed: the a53, 12-19, 100 s after each stop. Before it stops
//! anything the stop notes each device a process holds, but one held by a
//! service that stays, as init's own watchdogd, and refuses when there is
//! one and the base's busybox has no watchdog applet. After it, once a
//! device's holder has let it go, that applet is started on it, Linux's
//! stock feeder, in a session of its own; the start ends each with SIGTERM,
//! on which the applet writes the magic close, before the framework comes
//! back to open the device again. No device is named here, and no holder is
//! tied to its service: init tells a service's process only from Android 11
//! on, and what counts is that the device was let go.
use crate::os;
use std::time::Instant;

fn proc_of(p: i32, file: &str) -> String { os::sysp(&format!("/proc/{p}/{file}")) }
/// A process's command line's n-th word; its first, as init starts a
/// service, is the program its .rc line names.
fn word(p: i32, n: usize) -> String {
    let c = std::fs::read(proc_of(p, "cmdline")).unwrap_or_default();
    c.split(|b| *b == 0).nth(n).map(|w| String::from_utf8_lossy(w).into_owned()).unwrap_or_default()
}

/// Each watchdog device a process holds open, with that process.
fn holders() -> Vec<(String, i32)> {
    let mut out = vec![];
    for e in std::fs::read_dir(os::sysp("/proc")).into_iter().flatten().flatten() {
        let Ok(pid) = e.file_name().to_string_lossy().parse::<i32>() else { continue };
        for f in std::fs::read_dir(proc_of(pid, "fd")).into_iter().flatten().flatten() {
            let Ok(l) = std::fs::read_link(f.path()) else { continue };
            let l = l.to_string_lossy().into_owned();
            if l.starts_with("/dev/watchdog") && !out.contains(&(l.clone(), pid)) { out.push((l, pid)); }
        }
    }
    out
}

/// The devices a stop may leave unfed: each held by a process that runs none
/// of `kept`, the programs of the services that stay.
pub fn at_risk(kept: &[String]) -> Vec<String> {
    let mut devs: Vec<String> = vec![];
    for (d, p) in holders() {
        if !kept.contains(&word(p, 0)) && !devs.contains(&d) { devs.push(d); }
    }
    devs
}

/// Whether the base's busybox has the watchdog applet.
pub fn applet() -> bool {
    std::process::Command::new(os::bin("busybox")).arg("--list").output()
        .map(|o| String::from_utf8_lossy(&o.stdout).lines().any(|l| l == "watchdog")).unwrap_or(false)
}

/// What became of a device: fed by this process, held on by that one, or
/// let go with no feeder on it.
pub enum Fed { By(i32), Held(i32), Not }

/// busybox watchdog on `dev` once nothing holds it, waited for up to 30 s.
pub fn feed(dev: &str) -> Fed {
    let t = Instant::now();
    while let Some((_, p)) = holders().into_iter().find(|(d, _)| d == dev) {
        if t.elapsed() > os::millis(30_000) { return Fed::Held(p); }
        os::nap(200);
    }
    use std::os::unix::process::CommandExt;
    let null = || std::process::Stdio::null();
    let mut c = std::process::Command::new(os::bin("busybox"));
    c.args(["watchdog", "-F", dev]).stdin(null()).stdout(null()).stderr(null());
    // SAFETY: this program has one thread, so nothing is held at the fork
    unsafe { c.pre_exec(|| { let _ = crate::sys::new_session(); let _ = os::spare_me(); Ok(()) }); }
    let Ok(child) = c.spawn() else { return Fed::Not };
    let pid = child.id() as i32;
    let t = Instant::now();
    while t.elapsed() < os::millis(5_000) {
        if holders().contains(&(dev.to_string(), pid)) { return Fed::By(pid); }
        os::nap(100);
    }
    Fed::Not
}

/// Each feeder ended by SIGTERM, the applet's magic close, and waited for,
/// up to 5 s; a pid no longer busybox's watchdog is left alone.
pub fn release(pids: &[i32]) -> Vec<i32> {
    let bb = os::bin("busybox");
    let ours = |p: i32| {
        let exe = std::fs::read_link(proc_of(p, "exe")).map(|x| x.to_string_lossy().into_owned()).unwrap_or_default();
        exe == bb && word(p, 1) == "watchdog"
    };
    let mut left = vec![];
    for &p in pids {
        if !ours(p) { continue; }
        let _ = os::signal(p, crate::sys::c::SIGTERM);
        let t = Instant::now();
        while ours(p) && t.elapsed() < os::millis(5_000) { os::nap(100); }
        if ours(p) { left.push(p); }
    }
    left
}
