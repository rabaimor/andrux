//! initrc: dinit, the service manager, started from anything that runs as
//! root: init's own process or a line of an init script, an exploit's
//! payload, a root tool's su in a fully booted phone, or a root solution's
//! early hook. It assumes nothing of its caller.
//!
//! It goes on only as root; it enters init's own view of the mounts itself;
//! it checks that its tree can be read and that its SELinux context may run
//! dinit, and says which is not so and why; with dinit answering already it
//! starts nothing. It puts the tree's labels back when Android has changed
//! them (labels.rs). Then, at a new boot, the root is mounted onto itself
//! without Android's nosuid, so that the kernel honours setuid in it, and the
//! tree's run becomes a RAM folder, tmpfs, mounted
//! in init's view, given its owner, mode and label from the table, with
//! run/user/<uid> for each user of etc/passwd; tmp stays on storage unless
//! etc/fstab names it a tmpfs; dinit's OOM score is Linux's default, 0,
//! never its caller's; dinit starts at the root of the cgroups, out of any
//! process group Android gave its caller (os/cgroup.rs), or in the memory
//! group of an owner's limit (os/memory.rs). When it mounted run itself, a
//! new boot, it gives the kernel etc/hostname's name, for good (hostname.rs),
//! and runs tmpfiles' rules once. /dev/shm becomes a RAM folder when it is not there; etc/machine-id
//! is written once. It writes Android's environment for sshd's logins into
//! run/sshd/android-environ.conf. Then it starts dinit as root in its own
//! session, in its container mode, -o, with SERVICE as its first service,
//! boot without one, and returns once dinit answers.
//!
//! Contract: initrc [--guide] [SERVICE]; initrc --check, check.rs's, which
//! starts nothing; initrc --phone-down, down.rs's, a service's own process;
//! initrc --own-mount, the root's own mount alone, as the package's upgrade
//! asks for it under a running system: 0 once it is there. It ends 0 once dinit answers, 1
//! when it could not start it, said in one line, 2 when its words are wrong;
//! --guide shows dinit's line as any user and runs nothing. Its parts: this
//! file the checks and dinit's start; labels.rs the tree's SELinux labels;
//! ram.rs the root's own mount, the boot's RAM folders, run/user, /dev/shm and machine-id;
//! hostname.rs the machine's name; sshenv.rs sshd's environment; down.rs the
//! end of it all, when the phone goes down.
//!
//! What its rig proves, test/enter-rig.sh against a stand-in kernel: dinit
//! started with one environment, in its own session, from another view of
//! the mounts (18); the refusals, each with nothing started: not root, an
//! nsenter that leaves it outside init's view, /data not there, no dinit, a
//! context that may not run it (19); its own path proven in init's view
//! (21); run and tmp as RAM folders by the table and fstab, left as they are
//! when mounted, unmounted again when a label fails, /dev/shm and
//! machine-id kept, the hostname set at a new boot alone (18, 43, 44) and
//! again after Android's init (74); dinit under the memory limit (69); the
//! labels looked at, put back and asked for, a run cut off made again (72). No
//! kernel rig yet: its mounts run for real only on a phone. On the a53,
//! 12-19, from adb's root shell: its mounts, and dinit with a service, in
//! their own session, outlived Android's own stop and start, adbd's restart
//! among it.
mod check;
mod down;
mod hostname;
mod labels;
mod ram;
mod sshenv;
use crate::environ;
use crate::os;
use std::process::{Command, Stdio};

/// dinit's and every service's OOM score adjustment: Linux's default.
const OOM_SCORE_ADJ: &str = "0";

fn say(s: &str) { println!("{s}"); }
fn die(s: &str) -> ! {
    eprintln!("[-] initrc: {s}");
    std::process::exit(1)
}
fn ctx() -> String {
    let c = std::fs::read_to_string(os::sysp("/proc/self/attr/current")).unwrap_or_default();
    let c = c.trim_end_matches(['\n', '\0']).to_string();
    if c.is_empty() { "unknown".into() } else { c }
}
/// Whether a path is a mount point in this view: the fifth field of a line
/// of /proc/self/mountinfo.
fn mounted(p: &str) -> bool {
    std::fs::read_to_string(os::sysp("/proc/self/mountinfo"))
        .map(|t| t.lines().any(|l| l.split_whitespace().nth(4) == Some(p)))
        .unwrap_or(false)
}
fn same_file(a: &str, b: &str) -> bool {
    use std::os::unix::fs::MetadataExt;
    match (std::fs::metadata(a), std::fs::metadata(b)) {
        (Ok(x), Ok(y)) => x.dev() == y.dev() && x.ino() == y.ino(),
        _ => false,
    }
}
fn quiet(cmd: &str, args: &[&str]) -> bool {
    Command::new(cmd).args(args).env_clear().stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).status().map(|s| s.success()).unwrap_or(false)
}

/// As root, in init's own view of the mounts, where dinit runs: gone on there,
/// or ended with nothing run.
fn in_init_view(me: &str) {
    // As root only, read from the kernel, not from a tool.
    let uid = os::me();
    if uid != Some(0) {
        let m = uid.map(|x| x.to_string()).unwrap_or_else(|| "unknown".into());
        die(&format!("as root only, and this is uid {m}: start it from a root shell; nothing ran"));
    }

    // Init's own view of the mounts, once its own path names this same file there.
    let vme = os::view_of("self").unwrap_or_default();
    let vinit = os::view_of("1").unwrap_or_default();
    if vinit.is_empty() {
        die(&format!("init's view of the mounts can't be read, /proc/1/ns/mnt, in SELinux context {}: a root tool's own domain can, so start it from there; nothing ran", ctx()));
    }
    if vme != vinit {
        if !same_file(&format!("{}{me}", os::sysp("/proc/1/root")), me) {
            die(&format!("{me} does not name this file in init's own view, where dinit runs; nothing ran"));
        }
        if let Err(e) = os::enter_init_view() {
            die(&format!("it could not go on in init's view: {e}; nothing ran"));
        }
        if os::view_of("self").unwrap_or_default() != vinit {
            die("it could not go on in init's view: setns left it in another; nothing ran");
        }
    }
}

pub fn main(me: String, args: Vec<String>) -> i32 {
    let _ = std::env::set_current_dir("/");
    let r = os::root();
    let mut guide = false;
    let mut svc = "boot".to_string();
    match args.first().map(String::as_str) {
        Some("--check") if args.len() == 1 => return check::check(),
        Some("--phone-down") if args.len() == 1 => return down::wait(),
        // what an upgrade asks for, so that a running system has it at once
        Some("--own-mount") if args.len() == 1 => { in_init_view(&me); return if ram::own_mount() { 0 } else { 1 }; }
        Some(w @ ("--tried-start" | "--tried-su")) if args.len() == 2 => return check::tried(w, &args[1]),
        _ => {}
    }
    for a in &args {
        match a.as_str() {
            "--guide" => guide = true,
            "-h" | "--help" => {
                say(&format!("usage: {me} [--guide] [SERVICE] | --check"));
                say("  SERVICE    dinit's first service, boot without one");
                say("  --guide    what it would start, and nothing runs");
                say("  --check    whether this phone lets the system work, tried; nothing starts");
                return 0;
            }
            _ if a.starts_with('-') => { eprintln!("[-] initrc: no word {a} here; {me} -h shows them"); return 2; }
            _ => svc = a.clone(),
        }
    }
    if svc.is_empty() || !svc.chars().all(|c| c.is_ascii_alphanumeric() || "._@-".contains(c)) {
        eprintln!("[-] initrc: {svc} is no service name; nothing ran");
        return 2;
    }
    let di = os::bin("dinit");
    let ctl = os::bin("dinitctl");
    let log = os::var("log/dinit.log");
    let dargs = ["-s", "-o", "-q", "-l", log.as_str(), "-t", svc.as_str()];
    let cmd = format!("setsid {di} {}", dargs.join(" "));
    if guide {
        say(&format!("[*] dinit, the service manager, as root, in init's view, its first service {svc}:"));
        say(&format!("    {cmd}"));
        say("[*] initrc: shown, nothing ran");
        return 0;
    }

    in_init_view(&me);

    // The tree, read: /data not mounted yet, its key not yet in, or a file
    // that can't be read, each said by its cause.
    let data = std::fs::read_to_string(os::sysp("/proc/mounts"))
        .map(|t| t.lines().any(|l| l.split_whitespace().nth(1) == Some("/data")))
        .unwrap_or(false);
    if !data {
        die(&format!("/data is not mounted yet, so the tree {r} is not there: start it once Android has mounted /data, at post-fs-data or later; nothing ran"));
    }
    let lay = os::lib("base/layout");
    if let Err(e) = std::fs::read(&lay) {
        let t = e.to_string();
        if t.contains("key") || t.contains("Key") {
            die(&format!("{r} can't be read yet, its encryption key is not in: {t}; nothing ran"));
        }
        die(&format!("{lay} can't be read: {t}; nothing ran"));
    }
    let runnable = std::fs::metadata(&di).map(|m| { use std::os::unix::fs::PermissionsExt; m.is_file() && m.permissions().mode() & 0o111 != 0 }).unwrap_or(false);
    if !runnable {
        die(&format!("no service manager here, {di}: as root, apk add dinit; nothing ran"));
    }

    // With dinit answering already, nothing to start.
    if quiet(&ctl, &["list"]) {
        say("[+] initrc: dinit runs already: nothing started");
        return 0;
    }
    labels::labels();
    // Whether this SELinux context may run dinit at all: its own --version.
    match Command::new(&di).arg("--version").env_clear().stdin(Stdio::null()).output() {
        Ok(o) if o.status.success() => {}
        Ok(o) => {
            let out = format!("{}{}", String::from_utf8_lossy(&o.stdout), String::from_utf8_lossy(&o.stderr));
            die(&format!("dinit can't be run from SELinux context {}: {}; a root tool's own domain can, so start it from there, or give a line of an init script that domain; nothing ran", ctx(), out.trim_end()));
        }
        Err(e) => die(&format!("dinit can't be run from SELinux context {}: {e}; a root tool's own domain can, so start it from there, or give a line of an init script that domain; nothing ran", ctx())),
    }

    ram::own_mount();
    let newboot = ram::ram_folders(&lay);
    ram::run_user(newboot);
    ram::dev_shm();
    ram::machine_id();

    // Out of the caller's process group, which Android kills whole when it
    // ends that app or service: dinit starts at the cgroup's root.
    for r in os::leave_process_group() {
        match r {
            Ok(m) => say(&format!("[*] out of Android's process group, {m}")),
            Err(e) => say(&format!("[!] still in Android's process group, {e}: dinit ends when Android ends this caller")),
        }
    }
    // Under the owner's limit on the system's memory, when enter.conf sets one.
    if let Err(e) = os::limit_memory(false, |l| say(&format!("    {l}"))) { say(&format!("[!] the memory limit could not be set: {e}")); }
    // One umask for dinit and its services, Linux's own.
    crate::sys::set_umask(0o022);
    // One OOM score for dinit and every service, Linux's default, never the
    // caller's: adb's root shell is -1000, an app's su higher, an exploit's
    // shell anything. dinit takes it from this process at its start, and
    // each service from dinit. Android's lmkd kills only processes the
    // framework registered with it (LMK_PROCPRIO, read in AOSP's lmkd), so
    // this is the kernel's OOM killer's score alone.
    if std::fs::write(os::sysp("/proc/self/oom_score_adj"), OOM_SCORE_ADJ).is_err() {
        say(&format!("[!] the OOM score could not be set to {OOM_SCORE_ADJ}: dinit and its services keep this caller's, {}", std::fs::read_to_string(os::sysp("/proc/self/oom_score_adj")).unwrap_or_default().trim()));
    }

    // here, so its waiting process has left the caller's group too
    if newboot { hostname::set(); }

    // dinit's one environment, as the door builds a session's.
    let e = environ::build(Some(0));
    for l in &e.missing { say(l); }
    let mut env: Vec<(String, String)> = e.words.iter().filter_map(|w| w.split_once('=').map(|(a, b)| (a.to_string(), b.to_string()))).collect();
    env.push(("HOME".into(), format!("{r}/root")));
    env.push(("USER".into(), "root".into()));
    env.push(("LOGNAME".into(), "root".into()));
    env.push(("SHELL".into(), os::bin("sh")));

    sshenv::write(&me);

    // tmpfiles' rules once a boot, in dinit's own environment, before dinit.
    if newboot {
        let t = os::bin("tmpfiles");
        let runs = std::fs::metadata(&t).map(|m| { use std::os::unix::fs::PermissionsExt; m.is_file() && m.permissions().mode() & 0o111 != 0 }).unwrap_or(false);
        if runs {
            say("[*] a new boot: tmpfiles' rules, those for the boot among them:");
            say(&format!("    {t} --create --remove --boot"));
            match Command::new(&t).args(["--create", "--remove", "--boot"]).env_clear().envs(env.iter().cloned()).stdin(Stdio::null()).status() {
                Ok(st) if st.success() => {}
                Ok(st) => say(&format!("[!] tmpfiles ended with {}: a rule of it was not applied", st.code().unwrap_or(1))),
                Err(_) => say("[!] tmpfiles ended with 1: a rule of it was not applied"),
            }
        } else {
            say(&format!("[!] no tmpfiles, {t}: no rule of usr/lib/tmpfiles.d was applied"));
        }
    }

    say(&format!("[*] dinit, the service manager, as root, in init's view, its first service {svc}:"));
    say(&format!("    {cmd}"));
    #[cfg(feature = "rig")]
    os::log(&cmd);
    {
        use std::os::unix::process::CommandExt;
        let mut c = Command::new(&di);
        c.args(dargs).env_clear().envs(env.iter().cloned()).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
        unsafe { c.pre_exec(|| crate::sys::new_session()); }
        if let Err(e) = c.spawn() {
            die(&format!("dinit could not be started: {e}; its log: {log}"));
        }
    }
    for _ in 0..10 {
        std::thread::sleep(std::time::Duration::from_millis(500));
        if quiet(&ctl, &["list"]) {
            say(&format!("[+] initrc: dinit runs; its services: {ctl} list, its log {log}"));
            return 0;
        }
    }
    die(&format!("dinit did not answer within 5 s; its log: {log}"))
}
