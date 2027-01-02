//! The start: every service the stop took, asked of init in the reverse
//! order, the framework last; with no stop of this boot on record,
//! Android's own start. What ran in solo ends before anything else, the
//! watchdog still fed; then the stop's watchdog feeders, by their magic
//! close, so the framework can open its watchdog again; then the record
//! goes, which also ends the timer.
use super::{plan, record, say, solo, verbose, watchdog, FRAMEWORK};
use crate::os;
use std::time::Instant;

pub fn run() -> i32 {
    let _one = record::alone();
    back("by hand")
}

/// The start itself, by whoever holds the lock; how, for the state's line.
pub fn back(how: &str) -> i32 {
    let code = all();
    record::note(how, code);
    code
}

fn all() -> i32 {
    solo::off();
    let back: Vec<String> = match record::read() {
        Some(r) => {
            if !r.feeders.is_empty() {
                let left = watchdog::release(&r.feeders);
                if left.is_empty() { say(&format!("[*] the watchdog feeders ended by their magic close: {:?}", r.feeders)); }
                else { say(&format!("[-] watchdog feeders still running after SIGTERM: {left:?}; nothing started, since the framework could not open its watchdog")); solo::on(); return 1; }
            }
            r.stopped.into_iter().rev().collect()
        }
        None => {
            say("[*] no stop of this boot on record: Android's own start, the framework's services");
            FRAMEWORK.iter().rev().filter(|f| plan::state(f) == "stopped").map(|s| s.to_string()).collect()
        }
    };
    record::remove();
    say(&format!("[*] Android started again through init: {} services", back.len()));
    if verbose() { say(&format!("    setprop ctl.start NAME, for each of: {}", back.join(" "))); }
    let mut refused = vec![];
    for s in &back { if !os::set_prop("ctl.start", s) { refused.push(s.clone()); } }
    let t = Instant::now();
    let mut left: Vec<String> = back.iter().filter(|s| !refused.contains(s)).cloned().collect();
    while !left.is_empty() && t.elapsed() < os::millis(60_000) {
        os::nap(500);
        left.retain(|s| plan::state(s) != "running");
    }
    let mut code = 0;
    if !refused.is_empty() { say(&format!("[-] init refused to start {}", refused.join(" "))); code = 1; }
    // a oneshot service ends by itself: stopped again is its way
    if !left.is_empty() { say(&format!("[!] not running after 60 s: {}", left.join(" "))); }
    say(&format!("[+] Android is starting: {} services back, the framework with them", back.len() - left.len() - refused.len()));
    code
}
