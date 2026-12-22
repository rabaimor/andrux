//! Android's init and its processes, asked: the properties, bionic's own
//! calls in a release, the rig's props file and its stand-in setprop in the
//! rigs' build; the files init itself read; a signal; and the waits between,
//! which the rigs shorten.
#[cfg(feature = "rig")]
use super::{log, rig};
#[allow(unused_imports)]
use crate::sys;
use std::io;
use std::time::Duration;

/// Every property, name and value; the rig's file holds a line NAME=VALUE each.
pub fn props() -> Vec<(String, String)> {
    #[cfg(feature = "rig")]
    return std::fs::read_to_string(format!("{}/props", rig())).unwrap_or_default().lines()
        .filter_map(|l| l.split_once('=').map(|(n, v)| (n.to_string(), v.to_string()))).collect();
    #[cfg(not(feature = "rig"))]
    sys::props()
}
/// One property's value, None when it is not set.
pub fn prop(name: &str) -> Option<String> {
    #[cfg(feature = "rig")]
    return props().into_iter().find(|(n, _)| n == name).map(|(_, v)| v);
    #[cfg(not(feature = "rig"))]
    sys::prop(name)
}
/// Set a property, which for ctl.stop and ctl.start is asking init; false
/// when it was refused.
pub fn set_prop(name: &str, value: &str) -> bool {
    #[cfg(feature = "rig")]
    {
        log(&format!("setprop {name} {value}"));
        return std::process::Command::new(format!("{}/bin/setprop", rig())).args([name, value]).env_clear().status().map(|s| s.success()).unwrap_or(false);
    }
    #[cfg(not(feature = "rig"))]
    sys::set_prop(name, value)
}
/// The .rc files init reads: the root's own, init.environ.rc on every Android
/// and the rest on 7 to 10; then the system's folders and each maker's; then
/// every APEX's, by its plain folder, a versioned one being the same package
/// mounted a second time.
pub fn rc_files() -> Vec<std::path::PathBuf> {
    let list = |d: &str| {
        let mut v: Vec<_> = std::fs::read_dir(super::sysp(d)).into_iter().flatten().flatten().map(|e| e.path()).collect();
        v.sort();
        v
    };
    let mut dirs: Vec<String> = ["/", "/system/etc/init/hw", "/system/etc/init", "/system_ext/etc/init", "/product/etc/init", "/odm/etc/init",
        "/vendor/etc/init/hw", "/vendor/etc/init"].iter().map(|d| d.to_string()).collect();
    dirs.extend(list("/apex").iter().filter_map(|p| p.file_name()).map(|n| n.to_string_lossy()).filter(|n| !n.contains('@')).map(|n| format!("/apex/{n}/etc")));
    dirs.iter().flat_map(|d| list(d)).filter(|p| p.extension().map_or(false, |x| x == "rc")).collect()
}

/// A signal to a process; the rig's is a line and its stand-in kill, so a
/// number of its made-up /proc never reaches a process of the machine's.
pub fn signal(pid: i32, sig: i32) -> io::Result<()> {
    #[cfg(feature = "rig")]
    {
        log(&format!("kill -{sig} {pid}"));
        let ok = std::process::Command::new(format!("{}/bin/kill", rig())).args([format!("-{sig}"), pid.to_string()]).env_clear().status()?.success();
        return if ok { Ok(()) } else { Err(io::Error::new(io::ErrorKind::Other, "the rig's stand-in failed")) };
    }
    #[cfg(not(feature = "rig"))]
    sys::send_signal(pid, sig)
}

/// This process kept from the kernel's OOM killer, as Linux's watchdog
/// daemons keep themselves, whatever score its caller handed it.
pub fn spare_me() -> io::Result<()> { std::fs::write(super::sysp("/proc/self/oom_score_adj"), "-1000") }

/// The rigs' clock runs twenty times as fast.
const PACE: u32 = if cfg!(feature = "rig") { 20 } else { 1 };
pub fn millis(n: u64) -> Duration { Duration::from_millis(n) / PACE }
pub fn nap(ms: u64) { std::thread::sleep(millis(ms)) }
