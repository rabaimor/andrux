//! enter: the door, the one way into this system for every user.
//!
//!   enter                      a login as root, or as the user enter.conf names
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
//!      table's mode, and run/user/<uid>; out of the process group of the app
//!      the caller's shell is in, if it is in one; into the memory group of
//!      enter.conf's memory line, if it has one;
//!   6. the session's environment built whole; the drop, setgroups with the
//!      whole list, then the group, then the number, all three of each;
//!   7. the drop read back from /proc/self/status; umask 022; the home, with
//!      etc/skel on a first entry; the shell of the user's line, as a login.
//! Its parts: this file the words, who calls and the way into init's view;
//! user.rs step 3; inside.rs steps 5 to 7; landed.rs the session's start.
//!
//! Contract: the words above, -h for them; with -c it ends with the
//! command's exit code, without it the shell's; 1 with one line when it
//! enters nothing, every refusal before anything is made; --guide shows
//! every line and runs none. It never starts a shell for a drop the kernel
//! did not make as asked, read back. A command's words and the values handed
//! on keep their own bytes.
//!
//! What its rigs prove. test/enter-rig.sh, its logic against a stand-in
//! kernel (each act a logged line, each fault a file), cases 1 to 45 and 66
//! to 68: the refusals, the default user, the home and skel, the environment
//! whole and zygote's, the users' files, the groups, --dir, the read-back,
//! the memory limit.
//! test/kernel-rig.sh, by the kernel itself in a user namespace (cases 20 to
//! 27): from another view of the mounts into init's, uid, gid and the whole
//! group list set and read back, the home 0700 and run/user/<uid> made, skel
//! once, an app by number with bionic's name, root without a drop, uid 2000
//! refused, --dir in the same folder or another view's, --guide making
//! nothing; and the memory limit held by the kernel (61 to 63).
mod inside;
mod landed;
mod user;
use inside::in_init;
use user::resolve;
use crate::os;
use crate::say::{note, say, VERBOSE};
use std::ffi::{OsStr, OsString};
use std::os::unix::fs::MetadataExt;
use std::path::Path;
use std::sync::atomic::Ordering;

fn die(s: &str) -> ! {
    say(&format!("enter: {s}"));
    std::process::exit(1)
}

struct Door {
    guide: bool,
    user: String,
    hasc: bool,
    cmd: OsString,
    shell: String,
    dir: OsString,
    dirid: String,
    me_path: String,
    caller: Vec<(String, OsString)>,
}

struct Who { n: String, u: u32, g: u32, h: String, pw: bool, ps: String }

fn usage(me: &str, c: &str) {
    let r = os::root();
    for l in [
        format!("{me}: the door into this system, for every user, from any root shell."),
        String::new(),
        format!("usage: {me} [--verbose | --guide] [--shell SHELL] [USER] [-c COMMAND ...]"),
        String::new(),
        "  (nothing)   a login as root, or as the user ".to_string() + c + "'s user line",
        "              names".into(),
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
fn devino(p: impl AsRef<Path>) -> Option<String> {
    std::fs::metadata(p).ok().map(|m| format!("{}:{}", m.dev(), m.ino()))
}

/// A line that acts: shown with --verbose and --guide, not run with --guide.
fn doit(guide: bool, line: &str, act: impl FnOnce() -> std::io::Result<()>) -> bool {
    note(&format!("    {line}"));
    if guide { return true; }
    act().is_ok()
}

pub fn main(me_path: String, args: Vec<OsString>) -> i32 {
    // The caller's environment, read once; only the names below are ever used.
    let caller: Vec<(String, OsString)> = std::env::vars_os().filter_map(|(k, v)| Some((k.into_string().ok()?, v))).collect();
    let mut d = Door { guide: false, user: String::new(), hasc: false, cmd: OsString::new(), shell: String::new(), dir: OsString::new(), dirid: String::new(), me_path, caller };
    let c = os::etc("enter.conf");
    let mut i = 0;
    while i < args.len() {
        let a = args[i].to_string_lossy();
        match a.as_ref() {
            "-h" | "--help" => { usage(&d.me_path, &c); return 0; }
            "--verbose" => VERBOSE.store(true, Ordering::Relaxed),
            "--guide" => { d.guide = true; VERBOSE.store(true, Ordering::Relaxed); }
            "--shell" => {
                let Some(s) = args.get(i + 1).map(|s| s.to_string_lossy()) else { die("--shell needs a shell's full path after it; nothing was done") };
                if !s.starts_with('/') { die(&format!("--shell takes a full path, and '{s}' is none; nothing was done")); }
                if !plain_path(&s) { die(&format!("--shell: '{s}' holds a character or a form a line would take apart; nothing was done")); }
                d.shell = s.into_owned();
                i += 1;
            }
            "--dir" => {
                let Some(s) = args.get(i + 1) else { die("--dir needs a folder's full path after it; nothing was done") };
                if !Path::new(s).is_absolute() { die(&format!("--dir takes a full path, and '{}' is none; nothing was done", s.to_string_lossy())); }
                d.dir = s.clone();
                i += 1;
            }
            "-c" => {
                if i + 1 >= args.len() { die("-c needs a command after it; nothing was done"); }
                d.hasc = true;
                d.cmd = args[i + 1..].join(OsStr::new(" "));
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
                say(&format!("[!] {} can't be read here: the session starts in its home", d.dir.to_string_lossy()));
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
        note(&format!("    the session starts in {}, when {} may enter it and it is the same folder, {}", d.dir.to_string_lossy(), w.n, if d.dirid.is_empty() { "unread" } else { &d.dirid }));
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

