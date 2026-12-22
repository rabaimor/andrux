//! A limit on the memory everything in this system may use together, for an
//! owner who wants one: etc/enter.conf's line "memory 1500M". None is
//! shipped, and without the line nothing here is done.
//!
//! With it, initrc before dinit and enter before the drop put themselves into
//! one memory group, named as the root's folder: dinit, every service and
//! every session are born in it, and over the limit the kernel ends the
//! group's largest process, never one of Android's. The one value makes two
//! limits, the memory and a third of it more as swap: with the first alone a
//! job goes on into swap, and swap running low is what makes Android end its
//! apps (measured on the a53, Android 14, 12-22).
//!
//! Which group is told by what this kernel has, never by Android's version:
//! a hierarchy of memory's own, cgroup v1's, /dev/memcg on Android 14, whose
//! second limit is memory and swap together; else the one tree of cgroup v2,
//! where memory is switched on for the root's groups first and swap is
//! counted alone. A limit that can't be set leaves no new group behind, and
//! what was to start starts without one, said in a line by the caller.

use super::{etc, mkdir, mount_of, put, rmdir, root, sysp};
use crate::conf::Conf;

/// The least the line may say: under it the kernel would end the way in
/// itself, as for a value whose M was left out.
const LEAST: u64 = 64 << 20;
/// Whole pages, of the largest size an arm64 kernel has: a limit reads back
/// as it was written.
const PAGES: u64 = !0xffff;

/// A number of bytes as the kernel reads one, with K, M or G after it.
fn bytes(v: &str) -> Option<u64> {
    let shift = match v.bytes().last()? { b'K' | b'k' => 10, b'M' | b'm' => 20, b'G' | b'g' => 30, _ => 0 };
    let n = if shift == 0 { v } else { &v[..v.len() - 1] };
    if !n.bytes().all(|b| b.is_ascii_digit()) { return None; }
    n.parse::<u64>().ok()?.checked_mul(1 << shift)
}
/// A file of the kernel's, its end of line off; nothing when it can't be read.
fn read(p: &str) -> String { std::fs::read_to_string(sysp(p)).unwrap_or_default().trim().to_string() }
fn names_memory(p: &str) -> bool { read(p).split_whitespace().any(|c| c == "memory") }

/// Where memory's groups are, and whether in a hierarchy of its own, v1's.
fn hierarchy() -> Option<(String, bool)> {
    let mounts = read("/proc/self/mountinfo");
    if let Some(m) = mount_of("memory", &mounts) { return Some((m, true)); }
    let m = mount_of("", &mounts)?;
    names_memory(&format!("{m}/cgroup.controllers")).then_some((m, false))
}

/// This process into the system's memory group, under etc/enter.conf's limit;
/// without a memory line nothing. Each act is shown as the line to type, and
/// with guide none is done. A value changed since is set for all of the group.
/// An error says what the limit failed at.
pub fn limit_memory(guide: bool, show: impl Fn(&str)) -> Result<(), String> {
    let conf = Conf::read(&etc("enter.conf"));
    let Some(line) = conf.last("memory") else { return Ok(()) };
    let mem = bytes(line).filter(|n| *n >= LEAST).ok_or_else(|| format!("'{line}' is no size from 64M up, as 1500M or 2G is"))? & PAGES;
    let swap = mem / 3 & PAGES;
    let (top, own) = hierarchy().ok_or("no memory groups of the kernel's are mounted here")?;
    let write = |f: &str, words: &str| {
        show(&format!("echo {words} > {f}"));
        if guide { return Ok(()); }
        put(&sysp(f), &words.replace("$$", &std::process::id().to_string())).map_err(|e| format!("{f}: {e}"))
    };
    show(&format!("# at most {} MB of memory and {} MB of swap for all of this system together", mem >> 20, swap >> 20));
    let handed = format!("{top}/cgroup.subtree_control");
    if !own && !names_memory(&handed) { write(&handed, "+memory")?; }
    let dir = format!("{top}/{}", root().rsplit('/').next().unwrap_or_default());
    let new = !std::path::Path::new(&sysp(&dir)).is_dir();
    if new {
        show(&format!("mkdir {dir}"));
        if !guide { mkdir(&sysp(&dir)).or_else(|e| if e.kind() == std::io::ErrorKind::AlreadyExists { Ok(()) } else { Err(e) }).map_err(|e| format!("{dir}: {e}"))?; }
    }
    let set = limits(&dir, own, mem, swap, &write);
    if set.is_err() && new {
        let _ = rmdir(&sysp(&dir));
        return set;
    }
    // into a group that was there, the limit it had held on to, even when the
    // new one was refused
    write(&format!("{dir}/cgroup.procs"), "$$")?;
    set
}

/// The two limits, each written only when it is another than the group has.
fn limits(dir: &str, own: bool, mem: u64, swap: u64, write: &dyn Fn(&str, &str) -> Result<(), String>) -> Result<(), String> {
    let mut both = [("memory.max", mem), ("memory.swap.max", swap)];
    if own {
        // the groups under this one counted with it, as v2 always does
        let h = format!("{dir}/memory.use_hierarchy");
        if read(&h) != "1" { write(&h, "1")?; }
        both = [("memory.limit_in_bytes", mem), ("memory.memsw.limit_in_bytes", mem + swap)];
        // v1's kernel refuses memory above memory with swap: raised past what
        // that one is now, it goes first
        if read(&format!("{dir}/{}", both[1].0)).parse::<u64>().map_or(false, |now| mem > now) { both.reverse(); }
    }
    for (f, n) in both {
        let (f, n) = (format!("{dir}/{f}"), n.to_string());
        if read(&f) != n { write(&f, &n)?; }
    }
    Ok(())
}
