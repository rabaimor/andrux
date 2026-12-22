//! solo: dinit's service for the time Android is stopped, a name with no
//! process of its own, as boot is. What an owner enables in it, a network
//! above all, which a package's own service file sends there by dinit's
//! @meta enable-via, starts as a stop's last step and ends as a start's
//! first: beside Android's Wi-Fi ours keeps the phone off its network
//! (measured 2026-12-22). It ships with nothing in it, so nothing starts.
//!
//! dinit answers a stop of solo while what it held still ends (measured the
//! same day), so the start waits for that by dinit's own list, WAIT at most:
//! Android comes back whatever hangs. A service that another one of dinit's
//! needs too, boot's say, runs on, as dinit has it.
use super::say;
use crate::os;
use std::process::{Command, Stdio};
use std::time::Instant;

const SOLO: &str = "solo";
/// The most a stop or a start spends on solo, in ms; a service that does not
/// end by itself is killed by dinit after 10 s, unless its file says more.
const WAIT: u64 = 20_000;

/// The services enabled in it: its folder's links, each one's name a service's.
fn enabled() -> Vec<String> {
    let mut v: Vec<String> = std::fs::read_dir(os::etc(&format!("dinit.d/{SOLO}.d"))).into_iter().flatten().flatten()
        .map(|e| e.file_name().to_string_lossy().into_owned()).filter(|n| !n.starts_with('.')).collect();
    v.sort();
    v
}

/// dinitctl's answer; an error its own line, or that none came by the end.
fn dinitctl(end: Instant, words: &[&str]) -> Result<String, String> {
    let mut c = Command::new(os::bin("dinitctl")).args(words).env_clear()
        .stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped()).spawn().map_err(|e| format!("dinitctl: {e}"))?;
    while let Ok(None) = c.try_wait() {
        if Instant::now() > end { let _ = c.kill(); let _ = c.wait(); return Err(format!("dinitctl {}: no answer", words[0])); }
        os::nap(20);
    }
    let o = c.wait_with_output().map_err(|e| format!("dinitctl: {e}"))?;
    if o.status.success() { return Ok(String::from_utf8_lossy(&o.stdout).into_owned()); }
    Err(String::from_utf8_lossy(&o.stderr).lines().next().unwrap_or("dinitctl failed").to_string())
}

/// A service in dinit's list: its sign, ten characters wide, and its name.
struct Service { sign: String, name: String }
impl Service {
    fn up(&self) -> bool { self.sign.contains(['+', 's']) }
    fn starting(&self) -> bool { self.sign.contains("<<") }
    /// On its way out: ending, or to end once its start is through.
    fn ending(&self) -> bool { self.sign.contains(">>{") || self.sign.contains("<<{") }
}
fn list(end: Instant) -> Result<Vec<Service>, String> {
    let one = |l: &str| Some(Service { sign: l.get(..10)?.to_string(), name: l.get(11..)?.split(' ').next()?.to_string() });
    Ok(dinitctl(end, &["list"])?.lines().filter_map(one).collect())
}
/// The list once no service in it is on the move, or as it last was by the
/// end: a look that got no answer says nothing.
fn settled(end: Instant, moving: fn(&Service) -> bool) -> Vec<Service> {
    let mut all = vec![];
    while let Ok(now) = list(end) {
        all = now;
        if !all.iter().any(moving) { break; }
        os::nap(100);
    }
    all
}
/// Those of the names that are so in the list, a word each.
fn those(names: &[String], all: &[Service], so: impl Fn(&Service) -> bool) -> String {
    names.iter().filter(|n| all.iter().any(|s| s.name == **n && so(s))).cloned().collect::<Vec<_>>().join(" ")
}

/// Its part of the guide.
pub fn guide() {
    say(&format!("[*] last, dinit's service {SOLO} and what is enabled in it, {}: dinitctl start {SOLO}", match enabled() { v if v.is_empty() => "nothing now".to_string(), v => v.join(" ") }));
}

/// Android is stopped: solo on, and what is enabled in it with it. No dinit,
/// or a service that does not start, is said and holds nothing up.
pub fn on() {
    let (end, names) = (Instant::now() + os::millis(WAIT), enabled());
    // started with nothing in it too: what is enabled later starts at once
    let asked = dinitctl(end, &["start", "--no-wait", SOLO]);
    if names.is_empty() { return; }
    if let Err(e) = asked { say(&format!("[!] {} not started with Android stopped: {e}", names.join(" "))); return; }
    let all = settled(end, |s| s.name == SOLO && s.starting());
    let (up, starting) = (those(&names, &all, Service::up), those(&names, &all, Service::starting));
    let not: Vec<&str> = names.iter().map(|n| n.as_str()).filter(|n| !up.split(' ').chain(starting.split(' ')).any(|m| m == *n)).collect();
    if !up.is_empty() { say(&format!("[+] started with Android stopped, by dinit's {SOLO}: {up}")); }
    if !starting.is_empty() { say(&format!("[*] still starting after {} s: {starting}", WAIT / 1000)); }
    if !not.is_empty() { say(&format!("[!] enabled in {SOLO} and not started: {}; dinitctl status NAME says why", not.join(" "))); }
}

/// Before Android comes back: solo off, and every service gone that ran for
/// it alone, one its owner started by hand among them.
pub fn off() {
    let (end, names) = (Instant::now() + os::millis(WAIT), enabled());
    let before = match list(end) {
        Ok(all) => all,
        // no dinit, so nothing of its runs; said only where something is enabled
        Err(e) => { if !names.is_empty() { say(&format!("[*] nothing of dinit's {SOLO} to end: {e}")); } return; }
    };
    let ran = those(&names, &before, |s| s.up() || s.starting());
    let asked = dinitctl(end, &["stop", "--no-wait", "--force", SOLO]);
    // unasked, a release waits for an end that a service needed elsewhere never has
    for n in ran.split_whitespace() { let _ = dinitctl(end, &["release", "--no-wait", "--ignore-unstarted", n]); }
    if ran.is_empty() && asked.is_ok() { return; }
    let all = settled(end, Service::ending);
    let ending: Vec<&str> = all.iter().filter(|s| s.ending()).map(|s| s.name.as_str()).collect();
    let (on, gone) = (those(&names, &all, |s| s.up() && !s.ending()), those(&names, &all, |s| !s.up() && !s.starting() && !s.ending()));
    let gone: Vec<&str> = ran.split(' ').filter(|n| gone.split(' ').any(|g| g == *n)).collect();
    if !gone.is_empty() { say(&format!("[+] ended before Android comes back: {}", gone.join(" "))); }
    if !on.is_empty() { say(&format!("[*] in {SOLO}, and another service of dinit's needs it too, so it runs on: {on}")); }
    if !ending.is_empty() { say(&format!("[!] still ending after {} s, and Android comes back beside it: {}", WAIT / 1000, ending.join(" "))); }
    if let Err(e) = asked { say(&format!("[!] dinit's {SOLO} not stopped: {e}")); }
}
