//! What init runs and what the phone's own files say of it: init's services
//! by their init.svc.* properties, and from every .rc file init reads each
//! service's program and its critical and reboot_on_failure marks.
use super::{FRAMEWORK, HEAT, KEEP};
use crate::os;

/// Every service init has started this boot, by name, with its state:
/// running, stopped, restarting, stopping.
pub fn services() -> Vec<(String, String)> {
    let mut v: Vec<(String, String)> = os::props().into_iter()
        .filter_map(|(k, s)| k.strip_prefix("init.svc.").map(|n| (n.to_string(), s)))
        .collect();
    v.sort();
    v
}
pub fn state(name: &str) -> String { os::prop(&format!("init.svc.{name}")).unwrap_or_default() }

/// The folders init reads .rc files from, Android 8 on; every APEX's too.
fn rc_dirs() -> Vec<String> {
    let mut d: Vec<String> = ["/system/etc/init/hw", "/system/etc/init", "/system_ext/etc/init", "/product/etc/init",
        "/odm/etc/init", "/vendor/etc/init/hw", "/vendor/etc/init"].iter().map(|s| os::sysp(s)).collect();
    if let Ok(r) = std::fs::read_dir(os::sysp("/apex")) {
        for e in r.flatten() {
            let n = e.file_name().to_string_lossy().into_owned();
            if !n.contains('@') { d.push(os::sysp(&format!("/apex/{n}/etc"))); }
        }
    }
    d
}

/// A service as a .rc file writes it; fatal, when the file marks it critical
/// or reboot_on_failure.
pub struct Service { pub name: String, pub program: String, pub fatal: bool }

/// Every service the phone's .rc files write.
pub fn written() -> Vec<Service> {
    let mut out: Vec<Service> = vec![];
    for d in rc_dirs() {
        let Ok(r) = std::fs::read_dir(&d) else { continue };
        for e in r.flatten() {
            let p = e.path();
            if p.extension().map_or(true, |x| x != "rc") { continue; }
            let Ok(t) = std::fs::read_to_string(&p) else { continue };
            let mut inside = false;
            for l in t.lines() {
                let w: Vec<&str> = l.split_whitespace().collect();
                match w.first().copied() {
                    Some("service") => {
                        inside = w.len() > 2;
                        if inside { out.push(Service { name: w[1].to_string(), program: w[2].to_string(), fatal: false }); }
                    }
                    Some("on") | Some("import") => inside = false,
                    Some("critical") | Some("reboot_on_failure") if inside => {
                        if let Some(s) = out.last_mut() { s.fatal = true; }
                    }
                    _ => {}
                }
            }
        }
    }
    out
}

/// Whether a service is one of those that keep the phone cool.
pub fn cools(name: &str) -> bool { let n = name.to_ascii_lowercase(); HEAT.iter().any(|w| n.contains(w)) }

/// Why a running service stays, or None when the stop takes it.
pub fn why_kept(name: &str, written: &[Service]) -> Option<&'static str> {
    if KEEP.contains(&name) { return Some("its role"); }
    if FRAMEWORK.contains(&name) { return None; }
    if cools(name) { return Some("the phone's heat"); }
    if written.iter().any(|s| s.fatal && s.name == name) { return Some("marked critical or reboot_on_failure"); }
    None
}

/// The programs of the running services that stay.
pub fn kept_programs(running: &[String], written: &[Service]) -> Vec<String> {
    written.iter().filter(|s| running.contains(&s.name) && why_kept(&s.name, written).is_some()).map(|s| s.program.clone()).collect()
}

/// The stop's order: Android's own stop's, then every other running
/// service but the kept, by name.
pub fn plan(running: &[String], written: &[Service]) -> Vec<String> {
    let mut v: Vec<String> = FRAMEWORK.iter().filter(|f| running.iter().any(|r| r == *f)).map(|s| s.to_string()).collect();
    for r in running {
        if !v.contains(r) && why_kept(r, written).is_none() { v.push(r.clone()); }
    }
    v
}
