//! enter, steps 5 to 7, root in init's own view: the home on a first entry,
//! run/user/<uid>, the session's environment whole, the group list, the drop
//! and its read-back.
use super::landed::landed;
use super::{die, doit, view_ok, Door, Who};
use crate::conf::Conf;
use crate::environ;
use crate::os;
use crate::say::{note, say};
use crate::table;
use crate::users;
use std::ffi::OsString;

/// 5 and 6: root, in init's own view. In --guide the same lines are only
/// shown, from the view the guide was started in.
pub(super) fn in_init(d: &Door, w: &Who, c: &str) -> ! {
    let g = d.guide;
    if !g {
        let vnow = os::view_of("self").unwrap_or_default();
        let vinit = os::view_of("1").unwrap_or_default();
        if !view_ok(&vnow) || !view_ok(&vinit) {
            die(&format!("this view or init's can't be told by name ('{vnow}', '{vinit}'): nothing entered"));
        }
        if vnow != vinit {
            die(&format!("this shell does not stand in init's own view, {vinit}, but in {vnow}: nothing entered"));
        }
        note(&format!("[+] 5. in init's own view, {vnow}"));
    } else {
        note("[*] 5. in init's own view");
    }

    // The home, on a first entry: its mode the table's, one value changed
    // there alone, home/*'s line for every user and root's own line for
    // root; the user its owner; its label its folder's.
    let h = &w.h;
    let mut newhome = false;
    let hp = std::path::Path::new(h);
    if !hp.is_dir() {
        if hp.symlink_metadata().is_ok() { die(&format!("{h} is there and is no folder: nothing entered")); }
        let hk = if w.u == 0 { "root" } else { "home/*" };
        let lay = os::lib("base/layout");
        let hm = table::mode_of(&lay, hk).filter(|m| table::mode_ok(m)).unwrap_or_else(|| die(&format!("the table {lay} gives no mode for {hk}: nothing entered")));
        note(&format!("[*] a first entry: {}'s home, {h}", w.n));
        if !doit(g, &format!("mkdir {h}"), || os::mkdir(h)) { die(&format!("the home {h} could not be made: nothing entered")); }
        // the owner first, as chown would take a setgid bit away
        let ok = doit(g, &format!("chown {}:{} {h}", w.u, w.g), || os::chown(h, w.u, w.g))
            && doit(g, &format!("chmod {hm} {h}"), || os::chmod(h, &hm));
        if !ok {
            let _ = os::rmdir(h);
            die(&format!("the home {h} could not be given its mode or its owner, and was taken away again: nothing entered"));
        }
        newhome = !g;
    }

    // XDG_RUNTIME_DIR's folder, run/user/U, the user's alone, 0700, as
    // pam_rundir makes it; run/user itself 0755, root's.
    let ru = os::run("user");
    if !std::path::Path::new(&ru).is_dir() {
        let ok = doit(g, &format!("mkdir -p {ru}"), || os::mkdir_all(&ru)) && doit(g, &format!("chmod 0755 {ru}"), || os::chmod(&ru, "0755"));
        if !ok { say(&format!("[!] {ru} could not be made: XDG_RUNTIME_DIR names a folder that is not there")); }
    }
    let ruu = format!("{ru}/{}", w.u);
    if !std::path::Path::new(&ruu).is_dir() {
        let ok = doit(g, &format!("mkdir {ruu}"), || os::mkdir(&ruu))
            && doit(g, &format!("chown {}:{} {ruu}", w.u, w.g), || os::chown(&ruu, w.u, w.g))
            && doit(g, &format!("chmod 0700 {ruu}"), || os::chmod(&ruu, "0700"));
        if !ok { say(&format!("[!] {ruu} could not be made the user's: XDG_RUNTIME_DIR names a folder that is not its own")); }
    }

    // 6. The session's environment, whole: Android's own variables by name,
    // PATH, TMPDIR, LANG and XDG_RUNTIME_DIR; the caller's terminal and ssh
    // session, and the names of enter.conf's pass lines; nothing else.
    let mut words: Vec<OsString> = vec![];
    let mut path = String::new();
    if !g {
        let e = environ::build(Some(w.u));
        environ::warn(&e);
        path = e.path.clone();
        let handed = e.names.clone();
        for wd in &e.words {
            if wd.starts_with("PATH=") { continue; }
            words.push(wd.into());
        }
        let mut names: Vec<String> = ["TERM", "COLORTERM", "SSH_TTY", "SSH_CONNECTION", "SSH_CLIENT"].iter().map(|s| s.to_string()).collect();
        for n in Conf::read(c).words("pass") {
            if environ::ok_name(&n) { names.push(n); }
        }
        let mut passed: Vec<String> = vec![];
        for n in names {
            if handed.contains(&n) || passed.contains(&n) { continue; }
            if let Some((_, v)) = d.caller.iter().find(|(k, _)| *k == n) {
                if v.is_empty() { continue; }
                let mut wd = OsString::from(format!("{n}="));
                wd.push(v);
                words.push(wd);
                passed.push(n);
            }
        }
    }
    // The groups: the group of its line, and for a user of etc/passwd each
    // group of etc/group whose members name it; for any other user, inet.
    let mut gl = vec![w.g];
    if w.pw {
        gl.extend(users::groups_of(&os::etc("group"), &w.n, w.g));
    } else {
        gl.push(3003);
    }
    // Out of the process group of the app this was started from, which
    // Android freezes, counts and kills whole: the session ends with its
    // terminal, as on Linux.
    if g {
        for (mount, _) in os::process_groups() { if let Some(m) = mount { note(&format!("    echo $$ > {m}/cgroup.procs")); } }
    } else {
        for r in os::leave_process_group() {
            match r {
                Ok(m) => note(&format!("    out of Android's process group, {m}")),
                Err(e) => say(&format!("[!] still in Android's process group, {e}: this session ends when Android ends the app it was started from")),
            }
        }
    }
    // Under the owner's limit on the system's memory, when enter.conf sets one.
    if let Err(e) = os::limit_memory(g, |l| note(&format!("    {l}"))) { say(&format!("[!] the memory limit could not be set: {e}")); }
    // A normal process: the kernel may pick it when memory runs out.
    let oom = os::sysp("/proc/self/oom_score_adj");
    if !g {
        if std::fs::write(&oom, "0\n").is_err() { note(&format!("    {oom} could not be set to 0")); }
    } else {
        note(&format!("    echo 0 > {oom}"));
    }

    // The drop. Root needs none; any other user gets its whole group list,
    // its group and its number, each of the three ids alike, by the
    // kernel's own calls: no root solution's su, so any root shell enters
    // any user.
    let gs: Vec<String> = gl.iter().map(|x| x.to_string()).collect();
    if w.u == 0 {
        note("[*] 6. in, as root: no drop");
        if g { guide_end() }
    } else {
        note(&format!("[*] 6. in, as {}, uid {}: the drop", w.n, w.u));
        note(&format!("    setpriv --reuid={} --regid={} --groups={} --", w.u, w.g, gs.join(",")));
        if g { guide_end() }
        if let Err(e) = os::drop_to(w.u, w.g, &gl) {
            die(&format!("the drop to uid {}, group {}, groups {} failed: {e}; nothing was started", w.u, w.g, gs.join(" ")));
        }
        // 7. The drop read back, before anything of the user's runs: a drop
        // that kept root, kept a group of root's or left one out would hand
        // this session other powers than the user's, so it ends here.
        let ids = os::ids_of(&os::sysp("/proc/self/status"));
        let (hu, hg, hs) = match &ids { Some(i) => (i.uid.join(" "), i.gid.join(" "), i.groups.clone()), None => (String::new(), String::new(), vec![]) };
        let want_u = vec![w.u.to_string(); 4].join(" ");
        let want_g = vec![w.g.to_string(); 4].join(" ");
        let mut held = hu == want_u && hg == want_g;
        for x in &hs { if !gs.contains(x) { held = false; } }
        for x in &gs { if !hs.contains(x) { held = false; } }
        if !held {
            die(&format!("the kernel did not drop as the door asked, uid {}, group {}, groups {}; this session holds uid {hu}, group {hg}, groups {}; nothing was started", w.u, w.g, gs.join(" "), hs.join(" ")));
        }
    }
    landed(d, w, c, words, path, newhome)
}

fn guide_end() -> ! {
    say("[*] guide: nothing was run");
    std::process::exit(0)
}

