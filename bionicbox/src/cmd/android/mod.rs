//! af: Android's own userspace stopped and started again, the state andrux
//! is built and tested in. The name is Android framework's, two letters as
//! am, pm and wm, and one line of main.rs's table; Android's own
//! /system/bin/stop and start keep theirs. This folder and the record's in
//! run are named for what they are about, Android, not for the command.
//!
//! stop asks init, by ctl.stop, to stop every service of init's that runs,
//! the list read from init itself (its init.svc.* properties), never one of
//! ours: Android's own stop first, the framework and every app with zygote,
//! then the boot animation that stop starts, then the rest. Kept by role,
//! the same on every phone: process 1, which is no service; KEEP below,
//! device nodes, the watchdog's feeder, storage, adb as the way in, and the
//! binder's service managers; HEAT below, what keeps the phone cool; and
//! every service the phone's own .rc files mark critical or
//! reboot_on_failure, but the framework's, which Android's own stop takes.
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
//! shared storage, which Android's return ends (storage.rs); and it reads the
//! kernel's log since the stop for errors, and init's states for a service
//! restarting. By default Android comes back by itself after RETURN_MINUTES,
//! since a stop takes Wi-Fi and with it a way in over ssh.
//!
//! start ends solo and what runs in it, then asks init, by ctl.start, for
//! every service the stop took, in the reverse order, and waits until each
//! runs; with no stop of this boot on
//! record, Android's own start, the framework's services.
//!
//! One stop or start at a time: a second waits until the first has ended.
//! The work runs apart from its caller, in a session and at the cgroups'
//! root of its own, so a caller that ends with Android, an app's root shell,
//! never leaves it half done; the caller shows its lines.
//!
//! Contract: af stop [-f] [--for MINUTES | --stay] | stop --guide | start |
//! (no word: the state). As root only. 0 done, 1 refused or a service that did
//! not stop or come back, said in its line, 2 when its words are wrong.
//! The record: run/android/stopped, its boot id, the timer's process and
//! each service stopped, in RAM once andrux runs; beside it, environ,
//! zygote's environment, which the door reads while zygote is stopped.
mod network;
mod plan;
mod record;
mod solo;
mod watchdog;
mod start;
mod stop;
mod storage;
use crate::{os, sys};
pub use record::kept_environ;
use std::io::{Read, Write};

/// Kept by role, whatever the phone's files say.
pub const KEEP: &[&str] = &["ueventd", "watchdogd", "vold", "adbd", "servicemanager", "hwservicemanager", "vndservicemanager"];
/// Kept for the phone's heat: a service with one of these in its name. The
/// heat is held by the maker's own thermal service on some phones and by a
/// daemon beside it on others, thermal-engine or thermal_core, which
/// Android's registries do not name. horae is Oppo's, OnePlus's and
/// realme's: its service line stands in their phones' files, its driver
/// among their kernels' thermal ones (read 12-22). A maker's daemon under a
/// name not listed here is stopped with the rest, and nothing says so when
/// a service of these runs beside it.
pub const HEAT: &[&str] = &["thermal", "horae"];
/// Android's own stop's services, in its order; started again in reverse.
pub const FRAMEWORK: &[&str] = &["zygote", "zygote_secondary", "audioserver", "surfaceflinger", "netd"];
/// Minutes until Android comes back by itself after a stop, by default.
pub const RETURN_MINUTES: u64 = 10;

/// This command's name, its link's, as it was started, for the lines that
/// say what to type.
static NAME: std::sync::OnceLock<String> = std::sync::OnceLock::new();
pub fn name() -> &'static str { NAME.get().map_or("", |n| n.as_str()) }

/// A line for the caller; a caller gone is no fault of the work's.
pub fn say(s: &str) { let _ = writeln!(std::io::stdout(), "{s}"); }

pub fn main(me: String, args: Vec<String>) -> i32 {
    let _ = NAME.set(me.rsplit('/').next().unwrap_or_default().to_string());
    let w: Vec<&str> = args.iter().map(|s| s.as_str()).collect();
    let usage = || { eprintln!("usage: {me} stop [-f] [--for MINUTES | --stay] | stop --guide | start"); 2 };
    let (verb, rest) = match w.split_first() { Some((v, r)) => (*v, r), None => ("", &[][..]) };
    let mut minutes = Some(RETURN_MINUTES);
    let (mut guide, mut force) = (false, false);
    match verb {
        "start" | "" if rest.is_empty() => {}
        "-h" | "--help" if rest.is_empty() => { usage(); return 0; }
        "stop" => {
            let mut i = 0;
            while i < rest.len() {
                match rest[i] {
                    "--stay" => minutes = None,
                    "--guide" => guide = true,
                    "-f" => force = true,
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
