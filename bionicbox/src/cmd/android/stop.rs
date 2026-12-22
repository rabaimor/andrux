//! The stop: the plan from init's states and the phone's marks, each
//! service asked of init, the wait, what is left outside init's services,
//! the kernel's errors since, and the timer.
use super::{name, plan, record, say, watchdog, RETURN_MINUTES};
use crate::sys;
use std::io::{Read, Seek, SeekFrom};
use std::time::{Duration, Instant};

fn running() -> Vec<String> { plan::services().into_iter().filter(|(_, s)| s == "running").map(|(n, _)| n).collect() }

/// What a stop would take and keep, run by anyone; nothing asked of init.
pub fn guide() -> i32 {
    let (run, marked) = (running(), plan::marked());
    let p = plan::plan(&run, &marked);
    say(&format!("[*] init runs {} services; a stop asks init for {} of them, in this order:", run.len(), p.len()));
    say(&format!("    setprop ctl.stop NAME, for each of: {}", p.join(" ")));
    for r in &run { if let Some(w) = plan::why_kept(r, &marked) { say(&format!("[*] kept: {r}, {w}")); } }
    say(&format!("[*] {}: shown, nothing ran", name()));
    0
}

pub fn run(minutes: Option<u64>, force: bool) -> i32 {
    if let Some(mut r) = record::read() {
        // stopped already: only the timer changes
        r.timer = minutes.and_then(record::timer);
        if record::write(&r).is_err() { say(&format!("[-] {}: {} can't be written; the timer is as it was", name(), record::path())); return 1; }
        say(&format!("[*] Android is stopped already, since a stop of this boot: {} services", r.stopped.len()));
        match minutes { Some(m) => say(&format!("[*] it comes back by itself in {m} minutes")), None => say("[*] no timer: it stays stopped until start") }
        return 0;
    }
    let (run, marked) = (running(), plan::marked());
    let p = plan::plan(&run, &marked);
    // a watchdog only a stopped process feeds would restart the phone
    let wd = watchdog::orphaned(&p);
    if !wd.is_empty() && !watchdog::applet() {
        say(&format!("[-] {}: {} is fed by a process the stop takes, and {} has no watchdog applet to feed it after: nothing stopped, since the kernel would restart the phone once its timeout passed", name(), wd.join(" "), crate::os::bin("busybox")));
        return 1;
    }
    // the record first, so a start can always bring back what was taken
    let mut rec = record::Record { timer: None, since: record::now(), feeders: vec![], stopped: vec![] };
    if let Err(e) = record::write(&rec) {
        say(&format!("[-] {}: its record, {}, can't be written: {e}; nothing stopped, since a start would not know what to bring back", name(), record::path()));
        return 1;
    }
    let mut kmsg = std::fs::OpenOptions::new().read(true).custom_flags_nonblock().open("/dev/kmsg").ok();
    if let Some(k) = kmsg.as_mut() { let _ = k.seek(SeekFrom::End(0)); }
    say(&format!("[*] Android's userspace stopped through init: {} of its {} running services, nothing written", p.len(), run.len()));
    say(&format!("    setprop ctl.stop NAME, for each of: {}", p.join(" ")));
    say("[!] Wi-Fi goes with it, and every ssh session over it");
    let mut refused = vec![];
    for (i, s) in p.iter().enumerate() {
        if sys::set_prop("ctl.stop", s) { rec.stopped.push(s.clone()); } else { refused.push(s.clone()); }
        // the record kept whole as it grows; the framework's first
        if i + 1 == super::FRAMEWORK.len().min(p.len()) || i + 1 == p.len() { let _ = record::write(&rec); }
    }
    let _ = record::write(&rec);
    // Android's own stop starts the boot animation: it goes too
    std::thread::sleep(Duration::from_secs(2));
    if plan::state("bootanim") == "running" && sys::set_prop("ctl.stop", "bootanim") { say("[*] the boot animation the framework's stop started: stopped"); }
    let t = Instant::now();
    let mut left: Vec<String> = rec.stopped.clone();
    while !left.is_empty() && t.elapsed() < Duration::from_secs(20) {
        std::thread::sleep(Duration::from_millis(200));
        left.retain(|s| plan::state(s) != "stopped");
    }
    let mut code = 0;
    if !refused.is_empty() { say(&format!("[!] init refused ctl.stop for {}, still running by its property; the reason is init's line in the kernel's log below", refused.join(" "))); }
    if !left.is_empty() { say(&format!("[-] not stopped after 20 s: {}", left.join(" "))); code = 1; }
    say(&format!("[+] stopped: {} services; kept: {}", rec.stopped.len() - left.len(), running().join(" ")));
    for d in &wd {
        match watchdog::feed(d) {
            Some(pid) => { rec.feeders.push(pid); say(&format!("[+] {d}: its holder gone, fed by busybox's watchdog, process {pid}")); }
            None => { say(&format!("[-] {d}: no feeder started; the kernel restarts the phone once its timeout passes, unless {} start comes first", name())); code = 1; }
        }
    }
    let _ = record::write(&rec);
    outside(force);
    std::thread::sleep(Duration::from_secs(5));
    let again: Vec<String> = plan::services().into_iter().filter(|(_, s)| s == "restarting").map(|(n, _)| n).collect();
    if !again.is_empty() { say(&format!("[!] restarting: {}", again.join(" "))); code = 1; }
    if let Some(k) = kmsg.as_mut() { errors(k); }
    rec.timer = minutes.and_then(record::timer);
    let _ = record::write(&rec);
    match (minutes, rec.timer) {
        (Some(m), Some(pid)) => say(&format!("[*] Android comes back by itself in {m} minutes, process {pid}: {n} stop --stay keeps it stopped, {n} start brings it now", n = name())),
        (Some(_), None) => { say(&format!("[-] the timer could not start: {} start brings Android back", name())); code = 1; }
        _ => say(&format!("[*] no timer: {} start brings Android back; a stop without --stay comes back in {RETURN_MINUTES}", name())),
    }
    code
}

/// What is left outside init's services: no kernel thread, its cgroup no
/// process group of Android's. Named, never killed by default: on the a53
/// it was init's own helpers, the root solution's daemon and root shells.
/// With -f each is killed but this command's own callers and every process
/// of the caller's session, as a pipe's reader beside it (12-19: a grep
/// after it was killed), andrux's processes, its program under the tree or
/// a descendant of its dinit, and init's own helpers, which belong to
/// process 1.
fn outside(force: bool) {
    let parent = |p: &str| -> Option<String> {
        let st = std::fs::read_to_string(format!("/proc/{p}/stat")).ok()?;
        st.rsplit_once(')').and_then(|(_, r)| r.split_whitespace().nth(1)).map(|s| s.to_string())
    };
    // the session a process is in: the caller's is the waiting command's,
    // this work's parent, since the work began a session of its own
    let session = |p: &str| -> Option<String> {
        let st = std::fs::read_to_string(format!("/proc/{p}/stat")).ok()?;
        st.rsplit_once(')').and_then(|(_, r)| r.split_whitespace().nth(3)).map(|s| s.to_string())
    };
    let exe = |p: &str| std::fs::read_link(format!("/proc/{p}/exe")).map(|x| x.to_string_lossy().into_owned()).unwrap_or_default();
    let mut mine = vec![std::process::id().to_string()];
    let mut p = mine[0].clone();
    for _ in 0..32 {
        match parent(&p) { Some(pp) if pp != "0" && pp != "1" => { mine.push(pp.clone()); p = pp; } _ => break }
    }
    let theirs = mine.get(1).and_then(|p| session(p)).filter(|s| s != "0");
    let root = format!("{}/", crate::os::root());
    let dinit = crate::os::bin("dinit");
    let andrux = |p: &str| -> bool {
        let mut q = p.to_string();
        for _ in 0..32 {
            let e = exe(&q);
            if e.starts_with(&root) || e == dinit { return true; }
            match parent(&q) { Some(pp) if pp != "0" && pp != "1" => q = pp, _ => return false }
        }
        false
    };
    let (mut named, mut killed, mut kept) = (vec![], vec![], vec![]);
    for e in std::fs::read_dir("/proc").into_iter().flatten().flatten() {
        let n = e.file_name().to_string_lossy().into_owned();
        if !n.bytes().all(|b| b.is_ascii_digit()) || n == "1" || mine.contains(&n) { continue; }
        let Ok(cmd) = std::fs::read(format!("/proc/{n}/cmdline")) else { continue };
        if cmd.is_empty() { continue; }
        let cg = std::fs::read_to_string(format!("/proc/{n}/cgroup")).unwrap_or_default();
        if cg.lines().any(|l| l.starts_with("0::/uid_")) { continue; }
        let comm = std::fs::read_to_string(format!("/proc/{n}/comm")).unwrap_or_default();
        let who = format!("{n} {}", comm.trim());
        if !force { named.push(who); continue; }
        if exe(&n) == "/system/bin/init" || andrux(&n) || (theirs.is_some() && session(&n) == theirs) { kept.push(who); continue; }
        if sys::send_signal(n.parse().unwrap_or(0), sys::SIGKILL).is_ok() { killed.push(who); } else { named.push(who); }
    }
    if !named.is_empty() { say(&format!("[*] outside init's services, left as they are: {}", named.join(", "))); }
    if !kept.is_empty() { say(&format!("[*] outside init's services, kept: {}", kept.join(", "))); }
    if !killed.is_empty() { say(&format!("[!] outside init's services, killed by -f: {}", killed.join(", "))); }
}

/// The kernel's log since the stop began: its errors, the last few shown.
fn errors(k: &mut std::fs::File) {
    let (mut n, mut last) = (0, vec![]);
    let mut b = vec![0u8; 8192];
    loop {
        match k.read(&mut b) {
            Ok(0) => break,
            Ok(m) => {
                let rec = String::from_utf8_lossy(&b[..m]).into_owned();
                let Some((head, msg)) = rec.split_once(';') else { continue };
                let pri = head.split(',').next().and_then(|p| p.parse::<u32>().ok()).unwrap_or(7);
                if pri & 7 <= 3 { n += 1; last.push(msg.lines().next().unwrap_or("").to_string()); if last.len() > 6 { last.remove(0); } }
            }
            Err(e) if e.raw_os_error() == Some(32) => continue, // EPIPE: records overwritten, read on
            Err(_) => break,
        }
    }
    say(&format!("[*] the kernel's log since the stop: {n} errors"));
    for l in last { say(&format!("    {l}")); }
}

trait NonBlock { fn custom_flags_nonblock(&mut self) -> &mut Self; }
impl NonBlock for std::fs::OpenOptions {
    fn custom_flags_nonblock(&mut self) -> &mut Self { use std::os::unix::fs::OpenOptionsExt; self.custom_flags(0o4000) }
}
