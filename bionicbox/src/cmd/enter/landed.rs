//! enter, as the user: umask 022, the home, etc/skel on a first entry,
//! --dir kept when it is the same folder, and the shell started.
use super::{devino, die, Door, Who};
use crate::conf::Conf;
use crate::os;
use crate::say::{note, say};
use std::ffi::OsString;
use std::os::unix::fs::PermissionsExt;

/// As the user: umask, the home, the shell.
pub(super) fn landed(d: &Door, w: &Who, c: &str, mut words: Vec<OsString>, path: String, newhome: bool) -> ! {
    for (n, v) in [("HOME", &w.h), ("USER", &w.n), ("LOGNAME", &w.n), ("PATH", &path)] { words.push(format!("{n}={v}").into()); }
    // Linux's own umask, as init hands every process
    crate::sys::set_umask(0o022);
    // The shell: this entry's, --shell; its line's of etc/passwd;
    // enter.conf's shell; busybox's sh at usr/bin/sh; Android's own as the
    // last way in, so a tree without its sh still lets root in.
    let mut sh = d.shell.clone();
    if sh.is_empty() {
        if !w.ps.is_empty() { sh = w.ps.clone(); } else if let Some(s) = Conf::read(c).last("shell") { sh = s.to_string(); }
    }
    if sh.is_empty() { sh = os::bin("sh"); }
    let runnable = std::fs::metadata(&sh).map(|m| m.is_file() && m.permissions().mode() & 0o111 != 0).unwrap_or(false);
    if !runnable {
        let a = os::sysp("/system/bin/sh");
        say(&format!("[!] the shell {sh} is not there or can't be run: Android's own, /system/bin/sh, goes in its place"));
        sh = a;
    }
    let cwd = || std::env::current_dir().map(|p| p.to_string_lossy().into_owned()).unwrap_or_else(|_| "/".into());
    if std::env::set_current_dir(&w.h).is_ok() {
        // A first entry: the new home takes what etc/skel holds, as the user.
        let sk = os::etc("skel");
        if newhome && std::path::Path::new(&sk).is_dir() { skel(&sk, &w.h); }
    } else {
        say(&format!("[!] this session could not enter its home, {}: it stays in {}", w.h, cwd()));
    }
    // The place su was typed in, kept when the user may enter it and it is
    // the same folder: in this view the same path can name another.
    if !d.dir.is_empty() {
        let dir = d.dir.to_string_lossy();
        if std::env::set_current_dir(&d.dir).is_err() {
            say(&format!("[!] {} may not enter {dir}, or it is not there: the session starts in {}", w.n, cwd()));
        } else if devino(".").unwrap_or_default() != d.dirid || os::rig_fault("dir-other-view") {
            if std::env::set_current_dir(&w.h).is_err() { let _ = std::env::set_current_dir("/"); }
            say(&format!("[!] {dir} is another folder in this session's view than where su was typed: it starts in {}", cwd()));
        }
    }
    note(&format!("[+] in: {}, home {}, shell {sh}, in {}", w.n, w.h, cwd()));
    words.push(format!("SHELL={sh}").into());
    let argv: Vec<OsString> = if d.hasc { vec![(&sh).into(), "-c".into(), d.cmd.clone()] } else { vec![(&sh).into(), "-l".into()] };
    let e = crate::sys::exec(&sh, &argv, &words);
    die(&format!("the shell {sh} could not be started: {e}"))
}

/// A new home's first files, from etc/skel: a file copied, a link made again
/// to the same target, a folder made with the same mode and filled the same
/// way; any other kind passed over and said.
fn skel(from: &str, to: &str) {
    let mut names: Vec<String> = match std::fs::read_dir(from) {
        Ok(rd) => rd.filter_map(|e| e.ok()).map(|e| e.file_name().to_string_lossy().into_owned()).collect(),
        Err(_) => return,
    };
    // the shell's order: .[!.]*, then ..?*, then *
    names.sort_by_key(|n| (if n.starts_with("..") { 1 } else if n.starts_with('.') { 0 } else { 2 }, n.clone()));
    for n in names {
        let f = format!("{from}/{n}");
        let t = format!("{to}/{n}");
        let Ok(m) = std::fs::symlink_metadata(&f) else { say(&format!("[!] not copied into the new home: {f}")); continue };
        let ft = m.file_type();
        if ft.is_symlink() {
            let ok = std::fs::read_link(&f).ok().map(|l| os::symlink(&l.to_string_lossy(), &t).is_ok()).unwrap_or(false);
            if !ok { say(&format!("[!] not copied into the new home, a link: {f}")); }
        } else if ft.is_dir() {
            if os::mkdir_mode(&t, m.permissions().mode() & 0o7777).is_ok() {
                skel(&f, &t);
            } else {
                say(&format!("[!] not copied into the new home, a folder: {f}"));
            }
        } else if ft.is_file() {
            if os::copy(&f, &t).is_err() { say(&format!("[!] not copied into the new home: {f}")); }
        } else {
            say(&format!("[!] not copied into the new home, no file, link or folder: {f}"));
        }
    }
}
