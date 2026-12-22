//! Leaving the process group Android gave the caller. Android puts each
//! service and each app in a cgroup of its own, uid_<n>/pid_<n>, under
//! cgroup v2 at /sys/fs/cgroup since Android 10, there under apps/ or
//! system/ since 16, and under v1 at /acct before, and ends a service or an
//! app by killing every process in that cgroup: setsid leaves a session,
//! never a cgroup. Measured on the a53, Android 14, 12-19: a process put in
//! the Settings app's cgroup died at the app's force-stop; one moved to the
//! cgroup's root lived. Its processes are also counted, 32 over all apps,
//! and frozen with the app. So what must outlive its caller, dinit, the
//! switch's work and a session of the door's, moves itself to the root of
//! each hierarchy where its path is such a group, as init's own processes
//! and a root shell of adb's sit there.

use super::sysp;

/// Whether a cgroup path is one of Android's process groups, or in one:
/// uid_<n>/pid_<n>, wherever the path holds it.
fn is_process_group(p: &str) -> bool {
    let w: Vec<&str> = p.split('/').collect();
    let numbered = |s: &str, k: &str| s.strip_prefix(k).map_or(false, |n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()));
    w.windows(2).any(|x| numbered(x[0], "uid_") && numbered(x[1], "pid_"))
}
/// Whether a process, by its cgroup file's text, is in one of them.
pub fn in_process_group(cgroup: &str) -> bool { cgroup.lines().any(|l| l.splitn(3, ':').nth(2).map_or(false, is_process_group)) }

/// Whether a process leads one: the group is named for its own number.
pub fn leads_process_group(cgroup: &str, pid: i32) -> bool {
    let own = format!("/pid_{pid}");
    cgroup.lines().any(|l| l.splitn(3, ':').nth(2).map_or(false, |p| is_process_group(p) && p.ends_with(&own)))
}
/// A process out of the group Android's older freezer, cgroup v1's, holds it
/// in: moved to that hierarchy's root it runs, and a kill reaches it. Under
/// cgroup v2 a kill needs no such help.
pub fn thaw(pid: i32) {
    let (Ok(cg), Ok(mi)) = (std::fs::read_to_string(sysp(&format!("/proc/{pid}/cgroup"))), std::fs::read_to_string(sysp("/proc/self/mountinfo"))) else { return };
    for l in cg.lines() {
        let f: Vec<&str> = l.splitn(3, ':').collect();
        if f.len() < 3 || f[2] == "/" || !f[1].split(',').any(|c| c == "freezer") { continue; }
        if let Some(mp) = mount_of(f[1], &mi) { let _ = std::fs::write(sysp(&format!("{mp}/cgroup.procs")), pid.to_string()); }
    }
}

/// The mount point of the hierarchy a line of /proc/self/cgroup names:
/// cgroup2 for "0::", else the v1 mount carrying its controllers.
pub(super) fn mount_of(ctrls: &str, mountinfo: &str) -> Option<String> {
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

/// The process groups this process sits in: each hierarchy's mount, None
/// when it is not found, and the path there.
pub fn process_groups() -> Vec<(Option<String>, String)> {
    let (Ok(cg), Ok(mi)) = (std::fs::read_to_string(sysp("/proc/self/cgroup")), std::fs::read_to_string(sysp("/proc/self/mountinfo"))) else { return vec![] };
    cg.lines().filter_map(|l| {
        let mut f = l.splitn(3, ':').skip(1);
        let (ctrls, path) = (f.next()?, f.next()?);
        is_process_group(path).then(|| (mount_of(ctrls, &mi), path.to_string()))
    }).collect()
}

/// This process moved to the root of each hierarchy where it sits in a
/// process group; what was moved, as "mount: from", or why not.
pub fn leave_process_group() -> Vec<Result<String, String>> {
    let me = std::process::id().to_string();
    process_groups().into_iter().map(|(mount, path)| {
        let mp = mount.ok_or_else(|| format!("{path}: no mount of its hierarchy"))?;
        std::fs::write(sysp(&format!("{mp}/cgroup.procs")), &me).map_err(|e| format!("{mp}{path}: {e}"))?;
        Ok(format!("{mp}: from {path}"))
    }).collect()
}
