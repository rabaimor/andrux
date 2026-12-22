//! Who stands in Android's shared storage or on a card. As Android comes
//! back, its storage daemon, vold, takes each of its volumes down and puts it
//! up afresh, and first ends whoever has a folder, a root, a program, an open
//! file or a mapping there (read in its source, Android 7 to 16; seen on the
//! a53, 2026-12-22, a hold on the volume by any of its mounts). So the stop
//! names them, while there is time to step out. /data/media, where the shared
//! storage's files lie, is no volume of vold's: whoever stands there stays.
//! A process in a group of init's is left out: its service decides its end.
use super::say;
use crate::os;

/// The folders vold mounts in: the volumes as programs see them, the views
/// it makes those of, a card's own file system, a card taken as the phone's
/// own storage. The rest of /mnt is the maker's and no business of vold's.
const VOLUMES: [&str; 6] = ["/storage/", "/mnt/user/", "/mnt/pass_through/", "/mnt/runtime/", "/mnt/media_rw/", "/mnt/expand/"];

/// The first of a process's links and mappings that lies there, the ones
/// vold reads; each path as the process's own view of the mounts has it.
fn there(pid: &str) -> Option<String> {
    let of = |f: &str| std::path::PathBuf::from(os::sysp(&format!("/proc/{pid}/{f}")));
    let files = std::fs::read_dir(of("fd")).into_iter().flatten().flatten().map(|f| f.path());
    let links = ["cwd", "root", "exe"].iter().map(|f| of(f)).chain(files)
        .filter_map(|l| std::fs::read_link(l).ok()).map(|p| p.to_string_lossy().into_owned());
    let maps = std::fs::read(of("maps")).unwrap_or_default();
    let maps = String::from_utf8_lossy(&maps);
    let mapped = maps.lines().filter_map(|l| l.find('/').map(|i| l[i..].to_string()));
    links.chain(mapped).find(|p| VOLUMES.iter().any(|v| p.starts_with(v)))
}

/// Each of them named with what it has there; not this work, nor the command
/// that waits for it.
pub fn standing() {
    let ours = [std::process::id(), std::os::unix::process::parent_id()];
    let mut found: Vec<(u32, String)> = std::fs::read_dir(os::sysp("/proc")).into_iter().flatten().flatten()
        .filter_map(|e| e.file_name().to_string_lossy().parse().ok()).filter(|p| !ours.contains(p))
        .filter(|p| !os::in_process_group(&std::fs::read_to_string(os::sysp(&format!("/proc/{p}/cgroup"))).unwrap_or_default()))
        .filter_map(|p| there(&p.to_string()).map(|t| (p, t))).collect();
    if found.is_empty() { return; }
    found.sort();
    say("[!] ended once Android is back, for what they have open in /sdcard or on a card:");
    for (p, what) in &found {
        let name = std::fs::read_to_string(os::sysp(&format!("/proc/{p}/comm"))).unwrap_or_default();
        say(&format!("    {p} {}: {what}", name.trim()));
    }
    if found.iter().any(|(_, w)| w.contains("/emulated/")) { say("    the files of /sdcard are in /data/media/0 too: whoever has them open there lives on"); }
}
