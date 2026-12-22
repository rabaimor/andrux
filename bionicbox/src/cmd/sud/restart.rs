//! A restart of the phone, or its going off, heard as it begins, so that dinit
//! ends the services in order, as on any Linux. Android's init asks its own
//! services alone and kills every other process 6 seconds later. Before its
//! first signal, though, it writes the reason down (read in Android 8 to 16):
//! into /metadata/bootstat from 11 on, from 9 on as a property it keeps in
//! /data/property, in 8 into /data/misc/reboot. sud waits for these folders
//! beside its socket: no process or thread for it, and no wake but when
//! Android keeps a property.
//!
//! The reason's own file, written, is a restart: init writes it for nothing
//! else, and the next boot only reads and deletes it. Where Android has no
//! such file, 9 and 10, the word init acts on tells a restart from any other
//! property kept: sys.powerctl, which from Android 15 on can't be read any
//! more. Android 7 writes nothing down: there the services still end by force.
use super::log;
use crate::os;
use crate::sys::notify::{Folders, PLACED, WRITTEN};
use std::os::fd::RawFd;
use std::process::{Command, Stdio};

/// Android's root; the kernel rig's build has a folder of the tree for it,
/// its file props with a line NAME=VALUE for each property.
#[cfg(not(feature = "kfault"))]
fn android() -> String { String::new() }
#[cfg(feature = "kfault")]
fn android() -> String { os::run("sud/android") }
#[cfg(not(feature = "kfault"))]
fn word() -> String { os::prop("sys.powerctl").unwrap_or_default() }
#[cfg(feature = "kfault")]
fn word() -> String {
    std::fs::read_to_string(android() + "/props").unwrap_or_default().lines().find_map(|l| l.strip_prefix("sys.powerctl=").map(String::from)).unwrap_or_default()
}

/// The reason's own file: from Android 11 on, and in 8.
const REASON: [(&str, &str); 2] = [("/metadata/bootstat", "persist.sys.boot.reason"), ("/data/misc/reboot", "last_reboot_reason")];

/// Whether init's word ends every process: a restart of Android's userspace
/// alone does not, and a word init does not know does nothing.
fn ends_all(word: &str) -> bool {
    let mut w = word.split(',');
    matches!(w.next(), Some("reboot" | "shutdown" | "thermal-shutdown")) && w.next() != Some("userspace")
}

pub struct Restart { folders: Option<Folders>, told: bool }

impl Restart {
    pub fn listen() -> Restart {
        let at = android();
        let f = [("/metadata/bootstat", WRITTEN), ("/data/property", PLACED), ("/data/misc/reboot", WRITTEN)].map(|(p, what)| (format!("{at}{p}"), what));
        let folders = Folders::watch(&f).map_err(|e| log(&format!("a restart can't be heard, and will end the services by force: {e}"))).ok();
        Restart { folders, told: false }
    }
    /// The file poll waits for; below 0, which poll passes over, when there is none.
    pub fn fd(&self) -> RawFd { self.folders.as_ref().map_or(-1, Folders::fd) }
    /// Something came: dinit told, once, when it was a restart.
    pub fn heard(&mut self) {
        let came = self.folders.as_ref().map(Folders::read_off).unwrap_or_default();
        let written = REASON.iter().find(|(_, file)| came.iter().any(|(what, name)| what & WRITTEN != 0 && name == file));
        let word = word();
        if self.told || !(written.is_some() || ends_all(&word)) { return; }
        self.told = true;
        let why = written.and_then(|(folder, file)| std::fs::read_to_string(format!("{}{folder}/{file}", android())).ok()).unwrap_or(word);
        log(&format!("the phone goes down, {}: dinit ends the services", why.trim()));
        // its end is the kernel's to reap, as every start's
        if let Err(e) = Command::new(os::bin("dinitctl")).arg("shutdown").stdin(Stdio::null()).stdout(Stdio::null()).spawn() {
            log(&format!("dinit could not be told: {e}"));
        }
    }
}
