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
//! Android's values are read where its apps have them from: the export lines
//! of init's own files, and those of the file its load_exports names, the
//! class paths since Android 12. init exports each once, as it boots, so a
//! session has the same whether Android runs, is stopped or still boots: all
//! 18 were zygote's own on the a53, and the lines stand alike in Android 7 to
//! 16 (2026-12-22). PATH is the one init gives its services.
use crate::conf::Conf;
use crate::os;

pub const AOSP: &[&str] = &["ANDROID_BOOTLOGO", "ANDROID_ROOT", "ANDROID_ASSETS", "ANDROID_DATA", "ANDROID_STORAGE", "ANDROID_ART_ROOT", "ANDROID_RUNTIME_ROOT", "ANDROID_I18N_ROOT", "ANDROID_TZDATA_ROOT", "EXTERNAL_STORAGE", "ASEC_MOUNTPOINT", "DOWNLOAD_CACHE", "BOOTCLASSPATH", "DEX2OATBOOTCLASSPATH", "SYSTEMSERVERCLASSPATH", "STANDALONE_SYSTEMSERVER_JARS"];
pub const DEFAULT_PATH: &str = "/product/bin:/apex/com.android.runtime/bin:/apex/com.android.art/bin:/system_ext/bin:/system/bin:/system/xbin:/odm/bin:/vendor/bin:/vendor/xbin";

/// Whether a name may be handed to a session: a plain name; none the door
/// sets itself; no loader's; no socket of a service's; none a shell keeps.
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
    /// what of Android's could not be read, a line each
    pub missing: Vec<&'static str>,
}

/// The values of the wanted names a file of init's exports, the first of a
/// name taken; a line under a property's condition only while it holds, one
/// whose value init would build of properties left out.
fn exports(file: &std::path::Path, want: &[String], got: &mut Vec<(String, String)>) {
    let Ok(t) = std::fs::read(file) else { return };
    let mut runs = true;
    for l in String::from_utf8_lossy(&t).lines() {
        match l.split_whitespace().collect::<Vec<_>>().as_slice() {
            ["on", when @ ..] => runs = when.iter().filter_map(|w| w.strip_prefix("property:")?.split_once('='))
                .all(|(n, v)| os::prop(n).is_some_and(|now| v == "*" || v == now)),
            ["export", n, v] if runs && !v.contains("${") && want.iter().any(|w| w == n) && !got.iter().any(|(g, _)| g == n) =>
                got.push((n.to_string(), v.trim_matches('"').to_string())),
            ["load_exports", f] if runs => exports(std::path::Path::new(&os::sysp(f)), want, got),
            _ => {}
        }
    }
}

/// The PATH init gives its services, which every app has from them: in its
/// own environment since Android 9. On 7 and 8 init keeps it beside its own,
/// and it is read from the first process init started that has one, ueventd,
/// which runs from early boot to the end.
fn init_path() -> Option<String> {
    let of = |pid: &str| {
        let e = std::fs::read(os::sysp(&format!("/proc/{pid}/environ"))).ok()?;
        e.split(|b| *b == 0).find_map(|r| r.strip_prefix(b"PATH=")).map(|p| String::from_utf8_lossy(p).into_owned())
    };
    of("1").or_else(|| os::children_of_init().iter().find_map(|p| of(p)))
}
/// PATH as every entry has it: the tree's own folders, then Android's; the
/// one of root's tools ahead, as Alpine's, where the layout has it apart.
pub fn path() -> String {
    let sbin = if os::SBINDIR == os::BINDIR { String::new() } else { os::sbin("").trim_end_matches('/').to_string() + ":" };
    format!("{}:{sbin}{}:{}", os::local_bin(), os::bin("").trim_end_matches('/'), init_path().unwrap_or_else(|| DEFAULT_PATH.to_string()))
}

/// u: the entering user's number, None for what holds for every user alike.
pub fn build(u: Option<u32>) -> Env {
    let conf = Conf::read(&os::etc("enter.conf"));
    let mut want: Vec<String> = AOSP.iter().map(|s| s.to_string()).collect();
    want.extend(conf.words("android"));
    want.retain(|n| ok_name(n));
    let mut got = vec![];
    for f in os::rc_files() { exports(&f, &want, &mut got); }
    let mut missing = vec![];
    if got.is_empty() { missing.push("[!] no export line of init's own files could be read: Android's own variables are left out but PATH"); }
    let mut words: Vec<String> = got.iter().map(|(n, v)| format!("{n}={v}")).collect();
    let mut names: Vec<String> = got.into_iter().map(|(n, _)| n).collect();
    if init_path().is_none() { missing.push("[!] Android's own PATH could not be read: Android's default goes in its place"); }
    let path = path();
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
    Env { words, names, path, missing }
}

pub fn warn(e: &Env) { for l in &e.missing { crate::say::say(l); } }
