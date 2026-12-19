//! Leaving the process group Android gave the caller. Android puts each
//! service and each app in a cgroup of its own, uid_<n>/pid_<n>, under
//! cgroup v2 at /sys/fs/cgroup since Android 10 and under v1 at /acct
//! before, and ends a service or an app by killing every process in that
//! cgroup: setsid leaves a session, never a cgroup. Measured on the a53,
//! Android 14, 12-19: a process put in the Settings app's cgroup died at the
//! app's force-stop; one moved to the cgroup's root lived. So what must
//! outlive its caller, dinit and the switch's work, moves itself to the root
//! of each hierarchy where its path is such a group, as init's own processes
//! and a root shell of adb's sit there.

use super::sysp;

/// Whether a cgroup path is one of Android's process groups.
fn is_process_group(p: &str) -> bool {
    let w: Vec<&str> = p.trim_start_matches('/').split('/').collect();
    w.len() >= 2 && w[0].strip_prefix("uid_").map_or(false, |n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()))
        && w[1].strip_prefix("pid_").map_or(false, |n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()))
}

/// The mount point of the hierarchy a line of /proc/self/cgroup names:
/// cgroup2 for "0::", else the v1 mount carrying its controllers.
fn mount_of(ctrls: &str, mountinfo: &str) -> Option<String> {
    for l in mountinfo.lines() {
        let Some((left, right)) = l.split_once(" - ") else { continue };
        let Some(mp) = left.split_whitespace().nth(4) else { continue };
        let mut r = right.split_whitespace();
        let fs = r.next().unwrap_or("");
        let opts = r.nth(1).unwrap_or("");
        if ctrls.is_empty() && fs == "cgroup2" { return Some(mp.to_string()); }
        if !ctrls.is_empty() && fs == "cgroup" && ctrls.split(',').all(|c| opts.split(',').any(|o| o == c)) {
            return Some(mp.to_string());
        }
    }
    None
}

/// This process moved to the root of each hierarchy where it sits in a
/// process group; what was moved, as "mount: from", or why not.
pub fn leave_process_group() -> Vec<Result<String, String>> {
    let (Ok(cg), Ok(mi)) = (std::fs::read_to_string(sysp("/proc/self/cgroup")), std::fs::read_to_string(sysp("/proc/self/mountinfo"))) else { return vec![] };
    let mut out = vec![];
    for l in cg.lines() {
        let mut f = l.splitn(3, ':');
        let (_, ctrls, path) = (f.next(), f.next().unwrap_or(""), f.next().unwrap_or(""));
        if !is_process_group(path) { continue; }
        let Some(mp) = mount_of(ctrls, &mi) else { out.push(Err(format!("{path}: no mount of its hierarchy"))); continue };
        let me = std::process::id().to_string();
        match std::fs::write(sysp(&format!("{mp}/cgroup.procs")), &me) {
            Ok(()) => out.push(Ok(format!("{mp}: from {path}"))),
            Err(e) => out.push(Err(format!("{mp}{path}: {e}"))),
        }
    }
    out
}
