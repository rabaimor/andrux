//! What init runs and what the phone's own files mark fatal: init's
//! services by their init.svc.* properties, and the critical and
//! reboot_on_failure marks of every .rc file init reads.
use super::{FRAMEWORK, KEEP};
use crate::sys;

/// Every service init has started this boot, by name, with its state:
/// running, stopped, restarting, stopping.
pub fn services() -> Vec<(String, String)> {
    let mut v: Vec<(String, String)> = sys::props().into_iter()
        .filter_map(|(k, s)| k.strip_prefix("init.svc.").map(|n| (n.to_string(), s)))
        .collect();
    v.sort();
    v
}
pub fn state(name: &str) -> String { sys::prop(&format!("init.svc.{name}")).unwrap_or_default() }

/// The folders init reads .rc files from, Android 8 on; every APEX's too.
fn rc_dirs() -> Vec<String> {
    let mut d: Vec<String> = ["/system/etc/init/hw", "/system/etc/init", "/system_ext/etc/init", "/product/etc/init",
        "/odm/etc/init", "/vendor/etc/init/hw", "/vendor/etc/init"].iter().map(|s| s.to_string()).collect();
    if let Ok(r) = std::fs::read_dir("/apex") {
        for e in r.flatten() {
            let n = e.file_name().to_string_lossy().into_owned();
            if !n.contains('@') { d.push(format!("/apex/{n}/etc")); }
        }
    }
    d
}
/// Each service a .rc file marks critical or reboot_on_failure.
pub fn marked() -> Vec<String> {
    let mut out: Vec<String> = vec![];
    for d in rc_dirs() {
        let Ok(r) = std::fs::read_dir(&d) else { continue };
        for e in r.flatten() {
            let p = e.path();
            if p.extension().map_or(true, |x| x != "rc") { continue; }
            let Ok(t) = std::fs::read_to_string(&p) else { continue };
            let mut cur: Option<String> = None;
            for l in t.lines() {
                let w: Vec<&str> = l.split_whitespace().collect();
                match w.first().copied() {
                    Some("service") => cur = w.get(1).map(|s| s.to_string()),
                    Some("on") | Some("import") => cur = None,
                    Some("critical") | Some("reboot_on_failure") => {
                        if let Some(c) = &cur { if !out.contains(c) { out.push(c.clone()); } }
                    }
                    _ => {}
                }
            }
        }
    }
    out.sort();
    out
}

/// Why a running service stays, or None when the stop takes it.
pub fn why_kept(name: &str, marked: &[String]) -> Option<&'static str> {
    if KEEP.contains(&name) { return Some("its role"); }
    if FRAMEWORK.contains(&name) { return None; }
    if marked.iter().any(|m| m == name) { return Some("marked critical or reboot_on_failure"); }
    None
}

/// The stop's order: Android's own stop's, then every other running
/// service but the kept, by name.
pub fn plan(running: &[String], marked: &[String]) -> Vec<String> {
    let mut v: Vec<String> = FRAMEWORK.iter().filter(|f| running.iter().any(|r| r == *f)).map(|s| s.to_string()).collect();
    for r in running {
        if !v.contains(r) && why_kept(r, marked).is_none() { v.push(r.clone()); }
    }
    v
}
