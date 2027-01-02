//! af: Android's own userspace stopped and started again, the state andrux
//! is built and tested in. The name is Android framework's, two letters as
//! am, pm and wm, and one line of main.rs's table; Android's own
//! /system/bin/stop and start keep theirs. This folder and the record's in
//! run are named for what they are about, Android, not for the command.
//!
//! stop asks init, by ctl.stop, to stop every service of init's that runs,
//! the list read from init itself (its init.svc.* properties), never one of
//! ours: Android's own stop first, the framework and every app with zygote,
//! then the boot animation that stop starts, then the rest, and the apps
//! Android had frozen, which outlive zygote (apps.rs). What stays is
//! what etc/solo.conf names, five as shipped, each with what breaks without
//! it (tried one by one, 2026-12-22); with no such file nothing is stopped.
//! One more can't go: a service its .rc file marks reboot_on_failure, since
//! init restarts the phone on its end, a stop's too; that is said. A critical
//! one goes: init counts its crashes, never a stop asked of it.
//! A watchdog device that only a stopped process fed, as Samsung's is by
//! system_server, is fed by busybox's watchdog applet until start
//! (watchdog.rs). A stop asked of init is a kill of the service's whole
//! process group with a mark in init's memory that keeps it from starting
//! it again: nothing is written, so a reboot starts stock Android. Then it
//! leaves the kernel's network as Linux has it, for whatever network its
//! owner uses next (network.rs), and last it starts solo, the service of
//! dinit's in which an owner enables what shall run only while Android is
//! stopped (solo.rs). It names what is left outside init's services and kills
//! nothing of it, or with -f every one of them but its own callers and their
//! session, andrux's processes and init's own helpers, the root solution's
//! daemons and other root shells among them; it names who of it stands in the
//! shared storage, which Android's return ends (storage.rs); and it looks at
//! init's states for a service restarting. A stop that went well says so in
//! a line; names by the dozen and the kernel's errors since, most of them a
//! driver's usual talk, are said with -v, the errors also when something
//! did go wrong. Android stays stopped until start; only a caller who asks, by
//! --for, has it come back by itself after that many minutes, for work over a
//! network the stop takes.
//!
//! start ends solo and what runs in it, then asks init, by ctl.start, for
//! every service the stop took, in the reverse order, and waits until each
//! runs; with no stop of this boot on
//! record, Android's own start, the framework's services. It too names them
//! with -v alone.
//!
//! One stop or start at a time: a second waits until the first has ended.
//! The work runs apart from its caller, in a session and at the cgroups'
//! root of its own, so a caller that ends with Android, an app's root shell,
//! never leaves it half done; the caller shows its lines.
//!
//! Contract: af stop [-f] [-v] [--for MINUTES | --stay] | stop --guide |
//! start [-v] | (no word: the state). --stay says the default aloud, and ends
//! a timer set before. As root only. 0 done, 1 refused or a service that did
//! not stop or come back, said in its line, 2 when its words are wrong.
//! The record: run/android/stopped, its boot id, the timer's process and
//! each service stopped, in RAM once andrux runs.
mod apps;
mod network;
mod plan;
mod record;
mod solo;
mod watchdog;
mod start;
mod stop;
mod storage;
use crate::{os, sys};
use std::io::{Read, Write};

/// What stays, a name a line, the owner's file: as shipped, five, each with
/// what breaks without it.
pub const CONF: &str = "solo.conf";
/// The managers Android's services register with: the last to go and so the
/// first back.
pub const LAST: &[&str] = &["vndservicemanager", "hwservicemanager", "servicemanager"];
/// Android's own stop's services, in its order; started again in reverse.
pub const FRAMEWORK: &[&str] = &["zygote", "zygote_secondary", "audioserver", "surfaceflinger", "netd"];

/// This command's name, its link's, as it was started, for the lines that
/// say what to type.
static NAME: std::sync::OnceLock<String> = std::sync::OnceLock::new();
pub fn name() -> &'static str { NAME.get().map_or("", |n| n.as_str()) }

static VERBOSE: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
/// Whether -v asked for the long lines.
pub fn verbose() -> bool { VERBOSE.load(std::sync::atomic::Ordering::Relaxed) }

/// A line for the caller; a caller gone is no fault of the work's.
pub fn say(s: &str) { let _ = writeln!(std::io::stdout(), "{s}"); }

pub fn main(me: String, args: Vec<String>) -> i32 {
    let _ = NAME.set(me.rsplit('/').next().unwrap_or_default().to_string());
    let w: Vec<&str> = args.iter().map(|s| s.as_str()).collect();
    let usage = || { eprintln!("usage: {me} stop [-f] [-v] [--for MINUTES | --stay] | stop --guide | start [-v]"); 2 };
    let (verb, rest) = match w.split_first() { Some((v, r)) => (*v, r), None => ("", &[][..]) };
    // none: stopped until start, which --stay says aloud
    let mut minutes = None;
    let (mut guide, mut force) = (false, false);
    match verb {
        "start" | "" if rest.is_empty() => {}
        "start" if rest == ["-v"] => VERBOSE.store(true, std::sync::atomic::Ordering::Relaxed),
        "-h" | "--help" if rest.is_empty() => { usage(); return 0; }
        "stop" => {
            let mut i = 0;
            while i < rest.len() {
                match rest[i] {
                    "--stay" => minutes = None,
                    "--guide" => guide = true,
                    "-f" => force = true,
                    "-v" => VERBOSE.store(true, std::sync::atomic::Ordering::Relaxed),
                    "--for" => match rest.get(i + 1).and_then(|m| m.parse::<u64>().ok()) {
                        Some(n) if (1..=1440).contains(&n) => { minutes = Some(n); i += 1; }
                        _ => { eprintln!("[-] {me}: --for takes minutes, 1 to 1440; nothing ran"); return 2; }
                    },
                    _ => return usage(),
                }
                i += 1;
            }
        }
        _ => return usage(),
    }
    if guide { return stop::guide(); }
    if os::me() != Some(0) {
        eprintln!("[-] {me}: as root only, since it asks init; nothing ran");
        return 1;
    }
    match verb {
        "stop" => apart(|| stop::run(minutes, force)),
        "start" => apart(start::run),
        _ => record::state(),
    }
}

/// The work in a process of its own session at the cgroups' root, standing in
/// /, its lines relayed to the caller while the caller lasts; its exit code
/// returned.
fn apart(work: impl Fn() -> i32) -> i32 {
    let Ok((mut mine, theirs)) = std::os::unix::net::UnixStream::pair() else { return work() };
    match sys::do_fork() {
        Ok(0) => {
            drop(mine);
            let _ = sys::new_session();
            let _ = os::leave_process_group();
            // the timer and a watchdog's feeder come of it: in the caller's
            // folder, /sdcard say, Android's return would end them (storage.rs)
            let _ = std::env::set_current_dir("/");
            sys::set_signal(sys::c::SIGHUP, sys::SIG_IGN);
            use std::os::fd::AsRawFd;
            sys::dup_onto(theirs.as_raw_fd(), 1);
            sys::dup_onto(theirs.as_raw_fd(), 2);
            drop(theirs);
            let code = work();
            sys::exit_now(code)
        }
        Ok(p) => {
            drop(theirs);
            let mut b = [0u8; 4096];
            while let Ok(n) = mine.read(&mut b) {
                if n == 0 { break; }
                let _ = std::io::stdout().write_all(&b[..n]);
            }
            match sys::wait(p, 0) { Ok((_, st)) if st & 0x7f == 0 => (st >> 8) & 0xff, _ => 1 }
        }
        Err(_) => work(),
    }
}
