//! What init runs and what the phone's own files say of it: init's services
//! by their init.svc.* properties, and from every .rc file init reads each
//! service's program and its reboot_on_failure mark; and what of it stays.
use super::{say, CONF, FRAMEWORK, LAST};
use crate::os;

/// Every service init has started this boot, by name, with its state:
/// running, stopped, restarting, stopping. A label of the same form that
/// init never set is none, as init.svc.mediadrm, which an .rc file copies from
/// media's for old programs: init keeps a process number beside each service
/// it has started, init.svc_debug_pid.NAME, and beside no such label. Where
/// no service has one, on an Android before that, every label counts.
pub fn services() -> Vec<(String, String)> {
    let all = os::props();
    let started: std::collections::BTreeSet<&str> = all.iter().filter_map(|(k, _)| k.strip_prefix("init.svc_debug_pid.")).collect();
    let mut v: Vec<(String, String)> = all.iter()
        .filter_map(|(k, s)| k.strip_prefix("init.svc.").map(|n| (n.to_string(), s.clone())))
        .filter(|(n, _)| started.is_empty() || started.contains(n.as_str()))
        .collect();
    v.sort();
    v
}
pub fn state(name: &str) -> String { os::prop(&format!("init.svc.{name}")).unwrap_or_default() }

/// A service as a .rc file writes it; fatal, when the file marks it
/// reboot_on_failure: since Android 11 init restarts the phone on its end,
/// and looks at that before the mark of a stop asked of it (read, 11 to 16).
pub struct Service { pub name: String, pub program: String, pub fatal: bool }

/// Every service the phone's .rc files write.
pub fn written() -> Vec<Service> {
    let mut out: Vec<Service> = vec![];
    for f in os::rc_files() {
        let Ok(t) = std::fs::read_to_string(&f) else { continue };
        let mut inside = false;
        for l in t.lines() {
            let w: Vec<&str> = l.split_whitespace().collect();
            match w.first().copied() {
                Some("service") => {
                    inside = w.len() > 2;
                    if inside { out.push(Service { name: w[1].to_string(), program: w[2].to_string(), fatal: false }); }
                }
                Some("on") | Some("import") => inside = false,
                Some("reboot_on_failure") if inside => {
                    if let Some(s) = out.last_mut() { s.fatal = true; }
                }
                _ => {}
            }
        }
    }
    out
}

/// The names of etc/solo.conf, or why it can't be read: then nothing is
/// stopped, since a stop would take what Android can't come back without.
fn stays() -> Result<Vec<String>, String> {
    let path = os::etc(CONF);
    let t = std::fs::read_to_string(&path).map_err(|e| format!("{path}, which names what stays, can't be read: {e}; nothing stopped"))?;
    Ok(t.lines().filter_map(|l| l.split('#').next()).flat_map(|l| l.split_whitespace()).map(String::from).collect())
}

/// What a stop does: the services it takes, in its order; those that stay;
/// among them those that can't go though the file does not name them; and
/// what the file names that does not run here.
pub struct Plan { pub takes: Vec<String>, pub kept: Vec<String>, cant: Vec<String>, unknown: Vec<String>, programs: Vec<String> }

/// The order: Android's own stop's, then every other by name, the managers
/// last.
pub fn plan(running: &[String]) -> Result<Plan, String> {
    let (written, stays) = (written(), stays()?);
    let mut p = Plan { takes: vec![], kept: vec![], cant: vec![], unknown: stays.clone(), programs: vec![] };
    let first = FRAMEWORK.iter().map(|f| f.to_string()).filter(|f| running.contains(f));
    let rest = running.iter().filter(|r| !FRAMEWORK.contains(&r.as_str()) && !LAST.contains(&r.as_str())).cloned();
    let last = LAST.iter().map(|f| f.to_string()).filter(|f| running.contains(f));
    for s in first.chain(rest).chain(last) {
        let lines: Vec<&Service> = written.iter().filter(|w| w.name == s).collect();
        // a maker's name for a service of Android's: watchdogd-gsi runs watchdogd
        let names: Vec<&str> = std::iter::once(s.as_str()).chain(lines.iter().filter_map(|w| w.program.rsplit('/').next())).collect();
        let named = stays.iter().any(|n| names.contains(&n.as_str()));
        p.unknown.retain(|n| !names.contains(&n.as_str()));
        if !named && !lines.iter().any(|w| w.fatal) { p.takes.push(s); continue; }
        if !named { p.cant.push(s.clone()); }
        p.programs.extend(lines.iter().map(|w| w.program.clone()));
        p.kept.push(s);
    }
    Ok(p)
}
impl Plan {
    /// The programs of the services that stay.
    pub fn programs(&self) -> &[String] { &self.programs }
    /// What stays against the file's word, which its owner has to know.
    pub fn say_cant(&self) {
        if !self.cant.is_empty() { say(&format!("[!] stays though {} does not name it, since init would restart the phone on its end: {}", os::etc(CONF), self.cant.join(" "))); }
    }
    /// The file's names that no running service has: a mistyped one, or one
    /// this phone does not have.
    pub fn say_unknown(&self) {
        if !self.unknown.is_empty() { say(&format!("[*] named there and not running here: {}", self.unknown.join(" "))); }
    }
}
