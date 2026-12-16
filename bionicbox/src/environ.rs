//! The environment every entry starts from, built by root and handed on
//! whole, so nothing of the caller's, of init's or of the root solution's
//! reaches a session unless it is named here.
//!
//!   Android's own variables, each by its name, read from Android: AOSP's
//!     list, AOSP below, and etc/enter.conf's android lines; a name Android
//!     does not set is left out, and so is one no session may take.
//!   PATH: the tree's usr/local/bin and usr/bin, then Android's own, read
//!     from Android, or Android's default without it.
//!   TMPDIR: the tree's own tmp. LANG: C.UTF-8, bionic's one UTF-8 locale.
//!   XDG_RUNTIME_DIR: run/user/U, the user's own, when a user is named.
//! Android's values are read from zygote's environment: init starts with PATH
//! and its boot stamps alone and exports the rest later. zygote64 is found by
//! the first word of its command line, then zygote, the 32-bit one; either
//! counts only as root's and init's own child, since any app can give itself
//! the name. Two of one name, or none, and init's file alone is read.
use crate::conf::Conf;
use crate::os;

pub const AOSP: &[&str] = &["ANDROID_BOOTLOGO", "ANDROID_ROOT", "ANDROID_ASSETS", "ANDROID_DATA", "ANDROID_STORAGE", "ANDROID_ART_ROOT", "ANDROID_I18N_ROOT", "ANDROID_TZDATA_ROOT", "EXTERNAL_STORAGE", "ASEC_MOUNTPOINT", "DOWNLOAD_CACHE", "BOOTCLASSPATH", "DEX2OATBOOTCLASSPATH", "SYSTEMSERVERCLASSPATH", "STANDALONE_SYSTEMSERVER_JARS"];
pub const DEFAULT_PATH: &str = "/product/bin:/apex/com.android.runtime/bin:/apex/com.android.art/bin:/system_ext/bin:/system/bin:/system/xbin:/odm/bin:/vendor/bin:/vendor/xbin";

/// Whether a name may be handed to a session: a plain name; none the door
/// sets itself; no loader's; no socket of zygote's; none a shell keeps.
pub fn ok_name(n: &str) -> bool {
    if n.is_empty() || n.as_bytes()[0].is_ascii_digit() || !n.chars().all(|c| c.is_ascii_alphanumeric() || c == '_') { return false; }
    if matches!(n, "HOME" | "USER" | "LOGNAME" | "SHELL" | "PATH") || n.starts_with("ENTER_") || n.starts_with("LD_") || n.starts_with("ANDROID_SOCKET_") { return false; }
    !matches!(n, "KSH_VERSION" | "HISTSIZE" | "HISTFILE" | "TMOUT" | "COLUMNS" | "LINES" | "OPTIND" | "RANDOM" | "SECONDS" | "IFS" | "PPID" | "USER_ID" | "KSHUID" | "KSHGID" | "KSHEGID" | "BASHPID" | "EPOCHREALTIME" | "PGRP" | "ENV")
}

pub struct Env {
    /// NAME=VALUE, in order: Android's, then PATH, TMPDIR, LANG, XDG_RUNTIME_DIR
    pub words: Vec<String>,
    /// the names added beside PATH
    pub names: Vec<String>,
    pub path: String,
    pub nopath: bool,
    pub nozygote: bool,
}

/// Whether the process of the folder is the one named: the first word of its
/// command line that name, and root's child of init, by its status.
fn is_zygote(dir: &str, name: &str) -> bool {
    let c = match std::fs::read(format!("{dir}/cmdline")) { Ok(c) => c, Err(_) => return false };
    let first = c.split(|b| *b == 0).next().unwrap_or(&[]);
    if first != name.as_bytes() { return false; }
    let t = match std::fs::read_to_string(format!("{dir}/status")) { Ok(t) => t, Err(_) => return false };
    let (mut u, mut pp) = (String::new(), String::new());
    for l in t.lines() {
        let w: Vec<&str> = l.split_whitespace().collect();
        match w.first() {
            Some(&"Uid:") => u = w[1..w.len().min(5)].join(" "),
            Some(&"PPid:") => pp = w.get(1).unwrap_or(&"").to_string(),
            _ => {}
        }
    }
    u == "0 0 0 0" && pp == "1"
}

fn find_zygote() -> Option<(String, &'static str)> {
    let proc_ = os::sysp("/proc");
    let mut pids: Vec<String> = match std::fs::read_dir(&proc_) {
        Ok(d) => d.filter_map(|e| e.ok()).map(|e| e.file_name().to_string_lossy().into_owned())
            .filter(|n| !n.is_empty() && n.chars().all(|c| c.is_ascii_digit())).collect(),
        Err(_) => vec![],
    };
    pids.sort();
    for zn in ["zygote64", "zygote"] {
        let hits: Vec<String> = pids.iter().map(|p| format!("{proc_}/{p}")).filter(|d| is_zygote(d, zn)).collect();
        if hits.is_empty() { continue; }
        if hits.len() == 1 { return Some((hits[0].clone(), zn)); }
        return None;
    }
    None
}

/// u: the entering user's number, None for what holds for every user alike.
pub fn build(u: Option<u32>) -> Env {
    let conf = Conf::read(&os::etc("enter.conf"));
    let mut want: Vec<String> = AOSP.iter().map(|s| s.to_string()).collect();
    want.extend(conf.words("android"));
    let init = os::sysp("/proc/1/environ");
    let zy = find_zygote();
    let mut words: Vec<String> = vec![];
    let mut names: Vec<String> = vec![];
    let mut ipath = String::new();
    let mut nozygote = true;
    let mut sources: Vec<String> = vec![];
    if let Some((d, _)) = &zy { sources.push(format!("{d}/environ")); }
    sources.push(init.clone());
    for src in sources {
        let data = match std::fs::read(&src) { Ok(d) => d, Err(_) => continue };
        let before = words.len();
        for rec in data.split(|b| *b == 0) {
            let rec = String::from_utf8_lossy(rec);
            let Some((n, v)) = rec.split_once('=') else { continue };
            if n == "PATH" {
                if ipath.is_empty() { ipath = v.to_string(); }
                continue;
            }
            if !want.iter().any(|w| w == n) || !ok_name(n) || names.iter().any(|x| x == n) { continue; }
            words.push(rec.to_string());
            names.push(n.to_string());
        }
        if src == init { break; }
        // zygote's still the one read: a process that ended and left its number
        // to another in between is no source, and what it gave is taken back
        let (d, zn) = zy.as_ref().unwrap();
        if is_zygote(d, zn) {
            nozygote = false;
            continue;
        }
        words.truncate(before);
        names.clear();
        ipath.clear();
    }
    let mut nopath = false;
    if ipath.is_empty() {
        ipath = DEFAULT_PATH.to_string();
        nopath = true;
    }
    let path = format!("{}:{}:{}", os::local_bin(), os::bin("").trim_end_matches('/'), ipath);
    words.push(format!("PATH={path}"));
    if std::path::Path::new(&os::tmp()).is_dir() {
        words.push(format!("TMPDIR={}", os::tmp()));
        names.push("TMPDIR".into());
    }
    words.push("LANG=C.UTF-8".into());
    names.push("LANG".into());
    if let Some(u) = u {
        words.push(format!("XDG_RUNTIME_DIR={}", os::run(&format!("user/{u}"))));
        names.push("XDG_RUNTIME_DIR".into());
    }
    Env { words, names, path, nopath, nozygote }
}

pub fn warn(e: &Env) {
    if e.nopath { crate::say::say("[!] Android's own PATH could not be read: Android's default goes in its place"); }
    if e.nozygote { crate::say::say("[!] zygote's environment could not be read, no zygote64 or zygote of init's own or two of one: Android's own variables are left out but PATH"); }
}
