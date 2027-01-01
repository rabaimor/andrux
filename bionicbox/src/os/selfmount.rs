//! The tree in a mount of its own: a folder mounted onto itself, with setuid
//! honoured there. Android mounts /data nosuid, a flag of that one mount and
//! no mark on the files, so the kernel starts su, passwd and doas from such a
//! mount as on any Linux, and everywhere else on /data nothing changes.
//!
//! By the old mount call, which every Android's kernel has (mount_setattr came
//! with Linux 5.12), and by the call itself: a remount without the bind flag
//! would reach /data for every program on the phone.
//!
//! A file can't be hard-linked or renamed across a mount's edge, so the whole
//! root is one mount, never a folder of it. What is mounted inside it, run and
//! tmp, comes along, so it can be made under a running system too, as an
//! upgrade does: a program of before keeps its folder and its files, and every
//! path looked up from / on goes through the new mount.
use super::sysp;
#[cfg(feature = "rig")]
use super::{act::failed, fault, log};
use std::io;

/// A mount in this view, by mountinfo's own fields: the folder of its
/// filesystem that is mounted, where, and the mount's options.
struct Mount { from: String, at: String, options: String }

fn mounts() -> Vec<Mount> {
    std::fs::read_to_string(sysp("/proc/self/mountinfo")).unwrap_or_default().lines().filter_map(|l| {
        // a name's space is \040 there
        let mut w = l.split(' ').skip(3).map(|x| x.replace("\\040", " "));
        Some(Mount { from: w.next()?, at: w.next()?, options: w.next()? })
    }).collect()
}

/// The tree's mounts, the last made first: what is mounted inside a folder, and
/// the folder's own; a whole filesystem there, an owner's own disk for the
/// root, is not that. Each comes off by its path alone in this order, what lay
/// under a mount made later included, run above all, once on either side of it.
pub fn mounts_of(dir: &str) -> Vec<String> {
    let inside = format!("{dir}/");
    mounts().into_iter().rev().filter(|m| m.at.starts_with(&inside) || (m.at == dir && m.from != "/")).map(|m| m.at).collect()
}

/// The options of the mount a folder lies on: the longest mount point above
/// it, the last one mounted there.
fn options(dir: &str) -> String {
    let mut best = (0, String::new());
    for m in mounts() {
        let holds = m.at == "/" || dir == m.at || dir.strip_prefix(&m.at).is_some_and(|r| r.starts_with('/'));
        if holds && m.at.len() >= best.0 { best = (m.at.len(), m.options); }
    }
    best.1
}

/// The folder onto itself, its options what they were but nosuid; on a
/// refusal nothing stays mounted.
pub fn self_mount(dir: &str) -> io::Result<()> {
    let opts = format!("{},suid", options(dir));
    #[cfg(feature = "rig")]
    {
        log(&format!("mount -o rbind {dir} {dir}"));
        if fault("fail-bind") { return Err(failed()); }
        log(&format!("mount -o remount,bind,{opts} {dir}"));
        if fault("fail-remount") { let _ = super::umount(dir); return Err(failed()); }
        return Ok(());
    }
    #[cfg(not(feature = "rig"))]
    {
        crate::sys::bind_itself(dir)?;
        crate::sys::bind_options(dir, &opts).inspect_err(|_| { let _ = super::umount(dir); })
    }
}
