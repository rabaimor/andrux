//! The apps that outlive zygote. Android freezes an app in the background,
//! and a frozen one can't notice that Android has gone: it holds its memory
//! through the stop, and stays beside the new Android after it (measured on
//! the a53, 2026-12-22: four, one of them with 198 MB, another left by a stop
//! of two hours before). So once zygote is stopped each is killed and
//! thawed, since the older freezer keeps a kill waiting.
//!
//! An app is known by two things together: its program is zygote's,
//! app_process, and it leads a process group of its own, uid_<n>/pid_<its
//! own>, which Android makes for each app it starts. What an owner starts by
//! app_process sits in the group of the app it was started from, or in none.
use super::{plan, say};
use crate::{os, sys};
use std::time::Instant;

/// Each app still there, its number and its name.
fn left() -> Vec<(i32, String)> {
    let mut v = vec![];
    for e in std::fs::read_dir(os::sysp("/proc")).into_iter().flatten().flatten() {
        let Ok(pid) = e.file_name().to_string_lossy().parse::<i32>() else { continue };
        let of = |f: &str| os::sysp(&format!("/proc/{pid}/{f}"));
        let Ok(exe) = std::fs::read_link(of("exe")) else { continue };
        if !exe.file_name().map_or(false, |n| n.to_string_lossy().starts_with("app_process")) { continue; }
        if !os::leads_process_group(&std::fs::read_to_string(of("cgroup")).unwrap_or_default(), pid) { continue; }
        let name = std::fs::read(of("cmdline")).unwrap_or_default();
        let name = String::from_utf8_lossy(name.split(|b| *b == 0).next().unwrap_or_default()).into_owned();
        v.push((pid, name));
    }
    v.sort();
    v
}

/// Ended, once zygote is stopped; an owner who keeps zygote keeps its apps.
pub fn end() {
    if plan::state("zygote") != "stopped" { return; }
    let apps = left();
    for (pid, _) in &apps {
        let _ = os::signal(*pid, sys::SIGKILL);
        os::thaw(*pid);
    }
    if apps.is_empty() { return; }
    let t = Instant::now();
    let mut still = left();
    while !still.is_empty() && t.elapsed() < os::millis(5_000) {
        os::nap(100);
        still = left();
    }
    let of = |v: &[(i32, String)]| v.iter().map(|(p, n)| format!("{p} {n}")).collect::<Vec<_>>().join(", ");
    let gone: Vec<_> = apps.into_iter().filter(|a| !still.contains(a)).collect();
    if !gone.is_empty() { say(&format!("[+] apps that outlived zygote, frozen by Android, ended: {}", of(&gone))); }
    if !still.is_empty() { say(&format!("[!] apps still there after a kill: {}", of(&still))); }
}
