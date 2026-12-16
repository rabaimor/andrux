//! The numbers: a process's view of the mounts, Android's own names and
//! numbers, and a process's ids read back from its status file.
#[cfg(feature = "rig")]
use super::rig;
use super::sysp;
#[allow(unused_imports)]
use crate::sys;

/// The view of the mounts a process stands in, by name: mnt:[digits].
pub fn view_of(pid: &str) -> Option<String> {
    std::fs::read_link(sysp(&format!("/proc/{pid}/ns/mnt"))).ok().map(|p| p.to_string_lossy().into_owned())
}

/// Android's own number of a name, bionic's table and its rules for apps.
pub fn android_uid(name: &str) -> Option<u32> {
    #[cfg(feature = "rig")]
    {
        let o = std::process::Command::new(format!("{}/bin/id", rig())).args(["-u", name]).env_clear().output().ok()?;
        if !o.status.success() { return None; }
        return String::from_utf8_lossy(&o.stdout).trim().parse().ok();
    }
    #[cfg(not(feature = "rig"))]
    sys::ids_of_name(name).map(|(u, _)| u)
}
/// Android's own name of a number.
pub fn android_name(u: u32) -> Option<String> {
    #[cfg(feature = "rig")]
    {
        let o = std::process::Command::new(format!("{}/bin/id", rig())).args(["-nu", &u.to_string()]).env_clear().output().ok()?;
        if !o.status.success() { return None; }
        return Some(String::from_utf8_lossy(&o.stdout).trim().to_string());
    }
    #[cfg(not(feature = "rig"))]
    sys::name_of_uid(u)
}

/// The numbers of a process, by its status file: Uid's four, Gid's four, Groups.
pub struct Ids { pub uid: Vec<String>, pub gid: Vec<String>, pub groups: Vec<String> }
pub fn ids_of(status: &str) -> Option<Ids> {
    let t = std::fs::read_to_string(status).ok()?;
    let mut ids = Ids { uid: vec![], gid: vec![], groups: vec![] };
    for l in t.lines() {
        let mut w = l.split_whitespace();
        match w.next() {
            Some("Uid:") => ids.uid = w.map(String::from).collect(),
            Some("Gid:") => ids.gid = w.map(String::from).collect(),
            Some("Groups:") => ids.groups = w.map(String::from).collect(),
            _ => {}
        }
    }
    Some(ids)
}
/// The real number of this process, as its status file shows it.
pub fn me() -> Option<u32> {
    ids_of(&sysp("/proc/self/status"))?.uid.first()?.parse().ok()
}
