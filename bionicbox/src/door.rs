//! enter: the door, the one way into this system for every user.
//!
//!   enter                      a login as the default user
//!   enter USER                 a login as USER: a name of etc/passwd, a name
//!                              Android knows, or a number
//!   enter [USER] -c COMMAND    one command, by that user's shell
//!   enter --shell SHELL ...    this entry's shell, as su's -s
//!   enter --dir DIR ...        the session starts in DIR when the user may
//!                              enter it and it is the same folder as here
//!
//! Run by root alone, from any root shell. It assumes nothing of its caller:
//! a static program, so no loader reads the caller's environment, and it
//! reads only the caller's terminal, ssh's own names and enter.conf's pass
//! names from it. Its steps, each a line you could type; --guide prints
//! them and runs none:
//!   2. who calls, from /proc/self/status: root goes on;
//!   3. the user, from etc/passwd, else Android's own id;
//!   4. into init's own view of the mounts, setns, unless there already;
//!   5. in init's view, checked: the home made on a first entry, with the
//!      table's mode, and run/user/<uid>;
//!   6. the session's environment built whole; the drop, setgroups with the
//!      whole list, then the group, then the number, all three of each;
//!   7. the drop read back from /proc/self/status; umask 022; the home, with
//!      etc/skel on a first entry; the shell of the user's line, as a login.
use crate::conf::Conf;
use crate::environ;
use crate::os;
use crate::say::{note, say, VERBOSE};
use crate::table;
use crate::users::{self, By};
use std::os::unix::fs::{MetadataExt, PermissionsExt};
use std::sync::atomic::Ordering;

fn die(s: &str) -> ! {
    say(&format!("enter: {s}"));
    std::process::exit(1)
}

struct Door {
    guide: bool,
    user: String,
    hasc: bool,
    cmd: String,
    shell: String,
    dir: String,
    dirid: String,
    me_path: String,
    caller: Vec<(String, String)>,
}

struct Who { n: String, u: u32, g: u32, h: String, pw: bool, ps: String }

fn usage(me: &str, c: &str) {
    let r = os::root();
    for l in [
        format!("{me}: the door into this system, for every user, from any root shell."),
        String::new(),
        format!("usage: {me} [--verbose | --guide] [--shell SHELL] [USER] [-c COMMAND ...]"),
        String::new(),
        "  (nothing)   a login as the default user, the one ".to_string() + c + "'s user line",
        "              names, sys without it".into(),
        format!("  USER        a login as USER: a name of {r}/etc/passwd, a name Android"),
        "              knows, or a number".into(),
        "  -c COMMAND ...  every word after it is one command, run by that user's".into(),
        "              shell; the door's own lines go to the error output, and the".into(),
        "              exit code is the command's".into(),
        "  --shell SHELL  this entry's shell, by its full path, in place of the one".into(),
        "              the user's line of etc/passwd names".into(),
        "  --dir DIR   the session starts in DIR, by its full path, when the user".into(),
        "              may enter it, else in its home".into(),
        "  --verbose   each step as it runs".into(),
        "  --guide     every line root would run, and nothing runs".into(),
        "  -h, --help  this".into(),
        String::new(),
        format!("Run by root alone. From a terminal without root: su -c {me}"),
        "A user's home is made on its first entry: ".to_string() + &r + "/home/<name>,",
        format!("root's {r}/root."),
    ] {
        say(&l);
    }
}

fn plain_path(s: &str) -> bool {
    !s.ends_with('/') && !s.contains("//") && !s.contains("..") && s.chars().all(|c| c.is_ascii_alphanumeric() || "._/-".contains(c))
}
fn view_ok(v: &str) -> bool {
    v.strip_prefix("mnt:[").and_then(|x| x.strip_suffix(']')).map(|d| !d.is_empty() && d.chars().all(|c| c.is_ascii_digit())).unwrap_or(false)
}
fn devino(p: &str) -> Option<String> {
    std::fs::metadata(p).ok().map(|m| format!("{}:{}", m.dev(), m.ino()))
}

/// A line that acts: shown with --verbose and --guide, not run with --guide.
fn doit(guide: bool, line: &str, act: impl FnOnce() -> std::io::Result<()>) -> bool {
    note(&format!("    {line}"));
    if guide { return true; }
    act().is_ok()
}

pub fn main(me_path: String, args: Vec<String>) -> i32 {
    // The caller's environment, read once; only the names below are ever used.
    let caller: Vec<(String, String)> = std::env::vars_os()
        .filter_map(|(k, v)| Some((k.into_string().ok()?, v.into_string().ok()?)))
        .collect();
    let mut d = Door { guide: false, user: String::new(), hasc: false, cmd: String::new(), shell: String::new(), dir: String::new(), dirid: String::new(), me_path, caller };
    let c = os::etc("enter.conf");
    let mut i = 0;
    while i < args.len() {
        let a = args[i].as_str();
        match a {
            "-h" | "--help" => { usage(&d.me_path, &c); return 0; }
            "--verbose" => VERBOSE.store(true, Ordering::Relaxed),
            "--guide" => { d.guide = true; VERBOSE.store(true, Ordering::Relaxed); }
            "--shell" => {
                let Some(s) = args.get(i + 1) else { die("--shell needs a shell's full path after it; nothing was done") };
                if !s.starts_with('/') { die(&format!("--shell takes a full path, and '{s}' is none; nothing was done")); }
                if !plain_path(s) { die(&format!("--shell: '{s}' holds a character or a form a line would take apart; nothing was done")); }
                d.shell = s.clone();
                i += 1;
            }
            "--dir" => {
                let Some(s) = args.get(i + 1) else { die("--dir needs a folder's full path after it; nothing was done") };
                if !s.starts_with('/') { die(&format!("--dir takes a full path, and '{s}' is none; nothing was done")); }
                d.dir = s.clone();
                i += 1;
            }
            "-c" => {
                if i + 1 >= args.len() { die("-c needs a command after it; nothing was done"); }
                d.hasc = true;
                d.cmd = args[i + 1..].join(" ");
                break;
            }
            _ if a.starts_with('-') => die(&format!("no word '{a}' here: {} -h shows them; nothing was done", d.me_path)),
            _ => {
                if !d.user.is_empty() { die(&format!("one user at a time, and both '{}' and '{a}' were named; nothing was done", d.user)); }
                d.user = a.to_string();
            }
        }
        i += 1;
    }
    // --dir: its folder's device and inode, read here, in the caller's view,
    // before the door leaves it; a folder that can't be read is not kept.
    if !d.dir.is_empty() {
        match devino(&d.dir) {
            Some(x) => d.dirid = x,
            None => {
                say(&format!("[!] {} can't be read here: the session starts in its home", d.dir));
                d.dir.clear();
            }
        }
    }
    let _ = std::env::set_current_dir("/");

    // 2. Who calls: the real number of this process's Uid line.
    let me = os::me();
    if !d.guide && me != Some(0) {
        let m = me.map(|x| x.to_string()).unwrap_or_else(|| "unknown".into());
        die(&format!("it is run by root, and this shell is uid {m}: from a terminal without root, su -c {}; nothing was done", d.me_path));
    }
    // Root's own work stays tight: what it makes gets its mode by a line of
    // its own. A session's umask is another value, Linux's 022.
    crate::sys::set_umask(0o077);
    let w = resolve(&d, &c);

    note(&format!("[*] 3. the user: {}, uid {}, home {}", w.n, w.u, w.h));
    if !d.dir.is_empty() {
        note(&format!("    the session starts in {}, when {} may enter it and it is the same folder, {}", d.dir, w.n, if d.dirid.is_empty() { "unread" } else { &d.dirid }));
    }
    let ns = os::sysp("/proc/1/ns/mnt");
    if !d.guide {
        let vme = os::view_of("self").unwrap_or_default();
        let vinit = os::view_of("1").unwrap_or_default();
        if !view_ok(&vme) || !view_ok(&vinit) {
            die("this shell's own view of the mounts or init's can't be told by name: nothing was done");
        }
        if vme == vinit {
            note("[*] 4. in init's own view already");
            in_init(&d, &w, &c);
        }
        // This file must be this same file in init's view, where it goes on.
        let there = format!("{}{}", os::sysp("/proc/1/root"), d.me_path);
        if devino(&there).is_none() || devino(&there) != devino(&d.me_path) {
            die(&format!("this file's path, {}, does not name it in init's own view, where the door goes on: nothing was done", d.me_path));
        }
    }
    note("[*] 4. into init's own view");
    note(&format!("    nsenter --mount={ns} --"));
    if d.guide {
        in_init(&d, &w, &c);
    }
    if let Err(e) = os::enter_init_view() {
        die(&format!("init's own view of the mounts could not be entered: {e}; nothing was done"));
    }
    in_init(&d, &w, &c)
}

/// 3. The user.
fn resolve(d: &Door, c: &str) -> Who {
    let conf = Conf::read(c);
    let mut dflt = conf.last("user").map(|s| s.to_string()).unwrap_or_else(|| "sys".into());
    if !users::plain_name(&dflt) || dflt.as_bytes()[0].is_ascii_digit() {
        say(&format!("[!] the default user's name in {c}, '{dflt}', is no plain name: sys goes in its place"));
        dflt = "sys".into();
    }
    let user = if d.user.is_empty() { dflt } else { d.user.clone() };
    if !users::plain_name(&user) {
        die(&format!("'{user}' is no plain name or number of a user; nothing was done"));
    }
    if user.as_bytes()[0].is_ascii_digit() && users::number(&user).is_none() {
        die(&format!("'{user}' is no user's number as the door takes one, digits alone with no zero in front; nothing was done"));
    }
    let numeric = user.chars().all(|c| c.is_ascii_digit());
    let passwd = os::etc("passwd");
    let found = if numeric { users::pw_find(&passwd, By::Uid(&user)) } else { users::pw_find(&passwd, By::Name(&user)) };
    let r = os::root();
    let (n, u, g, ph, ps, pw) = match found {
        Some(p) => (p.name, p.uid, p.gid, p.home, p.shell, true),
        None => {
            let (n, u) = if !numeric {
                match os::android_uid(&user) {
                    Some(u) => (user.clone(), u),
                    None => die(&format!("no user '{user}': {passwd} lists no such name, and Android knows none; nothing was done")),
                }
            } else {
                let u: u32 = user.parse().unwrap();
                // a number Android has no name for goes by the number itself
                let n = os::android_name(u).filter(|n| users::plain_name(n)).unwrap_or_else(|| user.clone());
                (n, u)
            };
            (n, u, u, String::new(), String::new(), false)
        }
    };
    let h = if !ph.is_empty() { ph } else if u == 0 { format!("{r}/root") } else { format!("{r}/home/{n}") };
    Who { n, u, g, h, pw, ps }
}

/// 5 and 6: root, in init's own view. In --guide the same lines are only
/// shown, from the view the guide was started in.
fn in_init(d: &Door, w: &Who, c: &str) -> ! {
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
    let mut words: Vec<String> = vec![];
    let mut path = String::new();
    if !g {
        let e = environ::build(Some(w.u));
        environ::warn(&e);
        path = e.path.clone();
        let handed = e.names.clone();
        for wd in &e.words {
            if wd.starts_with("PATH=") { continue; }
            words.push(wd.clone());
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
                words.push(format!("{n}={v}"));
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

/// As the user: umask, the home, the shell.
fn landed(d: &Door, w: &Who, c: &str, mut words: Vec<String>, path: String, newhome: bool) -> ! {
    words.push(format!("HOME={}", w.h));
    words.push(format!("USER={}", w.n));
    words.push(format!("LOGNAME={}", w.n));
    words.push(format!("PATH={path}"));
    // Linux's own umask, as init hands every process
    crate::sys::set_umask(0o022);
    // The shell: this entry's, --shell; its line's of etc/passwd;
    // enter.conf's shell; busybox's sh at usr/bin/sh; Android's own as the
    // last way in, so a tree without its sh still lets root in.
    let mut sh = d.shell.clone();
    if sh.is_empty() {
        if !w.ps.is_empty() { sh = w.ps.clone(); } else if let Some(s) = Conf::read(c).last("shell") { sh = s.to_string(); }
    }
    if sh.is_empty() { sh = os::bin("sh"); }
    let runnable = std::fs::metadata(&sh).map(|m| m.is_file() && m.permissions().mode() & 0o111 != 0).unwrap_or(false);
    if !runnable {
        let a = os::sysp("/system/bin/sh");
        say(&format!("[!] the shell {sh} is not there or can't be run: Android's own, /system/bin/sh, goes in its place"));
        sh = a;
    }
    let cwd = || std::env::current_dir().map(|p| p.to_string_lossy().into_owned()).unwrap_or_else(|_| "/".into());
    if std::env::set_current_dir(&w.h).is_ok() {
        // A first entry: the new home takes what etc/skel holds, as the user.
        let sk = os::etc("skel");
        if newhome && std::path::Path::new(&sk).is_dir() { skel(&sk, &w.h); }
    } else {
        say(&format!("[!] this session could not enter its home, {}: it stays in {}", w.h, cwd()));
    }
    // The place su was typed in, kept when the user may enter it and it is
    // the same folder: in this view the same path can name another.
    if !d.dir.is_empty() {
        if std::env::set_current_dir(&d.dir).is_err() {
            say(&format!("[!] {} may not enter {}, or it is not there: the session starts in {}", w.n, d.dir, cwd()));
        } else if devino(".").unwrap_or_default() != d.dirid || os::rig_fault("dir-other-view") {
            if std::env::set_current_dir(&w.h).is_err() { let _ = std::env::set_current_dir("/"); }
            say(&format!("[!] {} is another folder in this session's view than where su was typed: it starts in {}", d.dir, cwd()));
        }
    }
    note(&format!("[+] in: {}, home {}, shell {sh}, in {}", w.n, w.h, cwd()));
    words.push(format!("SHELL={sh}"));
    let argv = if d.hasc { vec![sh.clone(), "-c".into(), d.cmd.clone()] } else { vec![sh.clone(), "-l".into()] };
    let e = crate::sys::exec(&sh, &argv, &words);
    die(&format!("the shell {sh} could not be started: {e}"))
}

/// A new home's first files, from etc/skel: a file copied, a link made again
/// to the same target, a folder made with the same mode and filled the same
/// way; any other kind passed over and said.
fn skel(from: &str, to: &str) {
    let mut names: Vec<String> = match std::fs::read_dir(from) {
        Ok(rd) => rd.filter_map(|e| e.ok()).map(|e| e.file_name().to_string_lossy().into_owned()).collect(),
        Err(_) => return,
    };
    // the shell's order: .[!.]*, then ..?*, then *
    names.sort_by_key(|n| (if n.starts_with("..") { 1 } else if n.starts_with('.') { 0 } else { 2 }, n.clone()));
    for n in names {
        let f = format!("{from}/{n}");
        let t = format!("{to}/{n}");
        let Ok(m) = std::fs::symlink_metadata(&f) else { continue };
        let ft = m.file_type();
        if ft.is_symlink() {
            let ok = std::fs::read_link(&f).ok().map(|l| os::symlink(&l.to_string_lossy(), &t).is_ok()).unwrap_or(false);
            if !ok { say(&format!("[!] not copied into the new home, a link: {f}")); }
        } else if ft.is_dir() {
            if os::mkdir_mode(&t, m.permissions().mode() & 0o7777).is_ok() {
                skel(&f, &t);
            } else {
                say(&format!("[!] not copied into the new home, a folder: {f}"));
            }
        } else if ft.is_file() {
            if os::copy(&f, &t).is_err() { say(&format!("[!] not copied into the new home: {f}")); }
        } else {
            say(&format!("[!] not copied into the new home, no file, link or folder: {f}"));
        }
    }
}
