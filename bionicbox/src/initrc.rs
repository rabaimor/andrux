//! initrc: dinit, the service manager, started from anything that runs as
//! root: init's own process or a line of an init script, an exploit's
//! payload, a root tool's su in a fully booted phone, or a root solution's
//! early hook. It assumes nothing of its caller.
//!
//! It goes on only as root; it enters init's own view of the mounts itself;
//! it checks that its tree can be read and that its SELinux context may run
//! dinit, and says which is not so and why; with dinit answering already it
//! starts nothing. Then the tree's run becomes a RAM folder, tmpfs, mounted
//! in init's view, given its owner, mode and label from the table, with
//! run/user/<uid> for each user of etc/passwd; tmp stays on storage unless
//! etc/fstab names it a tmpfs. When it mounted run itself, a new boot, it
//! runs tmpfiles' rules once. /dev/shm becomes a RAM folder when it is not
//! there; etc/machine-id is written once. It writes Android's environment
//! for sshd's logins into run/sshd/android-environ.conf. Then it starts
//! dinit as root in its own session, in its container mode, -o, with
//! SERVICE as its first service, boot without one, and returns once dinit
//! answers.
//!
//! usage: initrc [--guide] [SERVICE]
//! It ends 0 once dinit answers, 1 when it could not start it, said, 2 when
//! its words are wrong.
use crate::environ;
use crate::os;
use crate::table;
use std::process::{Command, Stdio};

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

pub fn main(me: String, args: Vec<String>) -> i32 {
    let _ = std::env::set_current_dir("/");
    let r = os::root();
    let mut guide = false;
    let mut svc = "boot".to_string();
    for a in &args {
        match a.as_str() {
            "--guide" => guide = true,
            "-h" | "--help" => {
                say(&format!("usage: {me} [--guide] [SERVICE]"));
                say("  SERVICE    dinit's first service, boot without one");
                say("  --guide    what it would start, and nothing runs");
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
        if !same_file(&format!("{}{me}", os::sysp("/proc/1/root")), &me) {
            die(&format!("{me} does not name this file in init's own view, where dinit runs; nothing ran"));
        }
        if let Err(e) = os::enter_init_view() {
            die(&format!("it could not go on in init's view: {e}; nothing ran"));
        }
        if os::view_of("self").unwrap_or_default() != vinit {
            die("it could not go on in init's view: setns left it in another; nothing ran");
        }
    }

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
    // Whether this SELinux context may run dinit at all: its own --version.
    match Command::new(&di).arg("--version").env_clear().stdin(Stdio::null()).output() {
        Ok(o) if o.status.success() => {}
        Ok(o) => {
            let out = format!("{}{}", String::from_utf8_lossy(&o.stdout), String::from_utf8_lossy(&o.stderr));
            die(&format!("dinit can't be run from SELinux context {}: {}; a root tool's own domain can, so start it from there, or give a line of an init script that domain; nothing ran", ctx(), out.trim_end()));
        }
        Err(e) => die(&format!("dinit can't be run from SELinux context {}: {e}; a root tool's own domain can, so start it from there, or give a line of an init script that domain; nothing ran", ctx())),
    }

    // tmp's line of etc/fstab, when one names it a tmpfs: its options.
    let tmpp = os::tmp();
    let mut ft = String::new();
    if let Ok(t) = std::fs::read_to_string(os::etc("fstab")) {
        for l in t.lines() {
            let w: Vec<&str> = l.split_whitespace().collect();
            if w.is_empty() || w[0].starts_with('#') { continue; }
            if w.get(1) == Some(&tmpp.as_str()) && w.get(2) == Some(&"tmpfs") {
                ft = w.get(3).unwrap_or(&"defaults").to_string();
            }
        }
    }
    let mut ram = vec![("run", os::run(""))];
    if !ft.is_empty() {
        if !ft.chars().all(|c| c.is_ascii_alphanumeric() || "=,._%-".contains(c)) {
            die(&format!("etc/fstab's options for {tmpp}, '{ft}', hold a character a line would take apart: nothing mounted; nothing ran"));
        }
        ram.push(("tmp", tmpp.clone()));
    }
    let mut newboot = false;
    for (p, path) in &ram {
        if mounted(path) {
            say(&format!("[+] {path} is a RAM folder already: left as it is"));
            continue;
        }
        let row = table::row(&lay, p).filter(|x| {
            !x.owner.is_empty() && x.owner.chars().all(|c| c.is_ascii_digit())
                && !x.group.is_empty() && x.group.chars().all(|c| c.is_ascii_digit())
                && !x.mode.is_empty() && x.mode.chars().all(|c| ('0'..='7').contains(&c))
                && x.label.contains(':')
        });
        let Some(row) = row else { die(&format!("the table, {lay}, gives {p} no owner, mode or label: nothing mounted; nothing ran")) };
        let pp = std::path::Path::new(path);
        if !pp.is_dir() || pp.symlink_metadata().map(|m| m.file_type().is_symlink()).unwrap_or(true) {
            die(&format!("{path} is not a folder: nothing mounted; nothing ran"));
        }
        let mut o = format!("mode={},nosuid,nodev", row.mode);
        if *p == "tmp" && ft != "defaults" { o = format!("{o},{ft}"); }
        say(&format!("[*] {path}, a RAM folder, as Linux's /{p}:"));
        say(&format!("    mount -t tmpfs -o {o} tmpfs {path}"));
        if os::mount_tmpfs(path, &o).is_err() {
            die(&format!("{path} could not be mounted as a RAM folder, in SELinux context {}; nothing ran", ctx()));
        }
        // its owner and label from the table, as every folder of the tree gets them
        let (u, g) = (row.owner.parse().unwrap_or(0), row.group.parse().unwrap_or(0));
        if os::chown(path, u, g).is_err() || os::set_label(path, &row.label).is_err() {
            let _ = os::umount(path);
            die(&format!("{path} could not be given its owner or its label, and was unmounted again; nothing ran"));
        }
        if *p == "run" { newboot = true; }
    }
    if ram.len() == 1 {
        say(&format!("[+] {tmpp} stays on storage, as Alpine's /tmp: a line of etc/fstab naming it a tmpfs puts it in RAM"));
    }

    // run/user, 0755, and each user's own folder of etc/passwd's in it, 0700.
    let ru = os::run("user");
    if newboot || !std::path::Path::new(&ru).is_dir() {
        if os::mkdir_all(&ru).is_ok() && os::chmod(&ru, "0755").is_ok() {
            if let Ok(t) = std::fs::read_to_string(os::etc("passwd")) {
                for l in t.lines() {
                    let f: Vec<&str> = l.splitn(5, ':').collect();
                    let (Some(pn), Some(pu), Some(pg)) = (f.first(), f.get(2), f.get(3)) else { continue };
                    if pu.is_empty() || !pu.chars().all(|c| c.is_ascii_digit()) || pg.is_empty() || !pg.chars().all(|c| c.is_ascii_digit()) { continue; }
                    let d = format!("{ru}/{pu}");
                    if std::path::Path::new(&d).is_dir() { continue; }
                    let ok = os::mkdir(&d).is_ok() && os::chown(&d, pu.parse().unwrap_or(0), pg.parse().unwrap_or(0)).is_ok() && os::chmod(&d, "0700").is_ok();
                    if !ok { say(&format!("[!] {d} could not be made {pn}'s")); }
                }
            }
            say(&format!("[+] {ru}: each user's XDG_RUNTIME_DIR"));
        } else {
            say(&format!("[!] {ru} could not be made: XDG_RUNTIME_DIR names folders that are not there"));
        }
    }

    // /dev/shm: a RAM folder, 1777, in init's view, made when it is not there.
    let shm = os::sysp("/dev/shm");
    let sp = std::path::Path::new(&shm);
    if mounted(&shm) {
        say("[+] /dev/shm is a RAM folder already: left as it is");
    } else if sp.symlink_metadata().map(|m| m.file_type().is_symlink() || !m.is_dir()).unwrap_or(false) {
        say("[!] /dev/shm is there and is no folder: left as it is");
    } else if os::mkdir_all(&shm).is_ok() && os::mount_tmpfs(&shm, "mode=1777,nosuid,nodev").is_ok() {
        say("[+] /dev/shm: a RAM folder, mode 1777");
    } else {
        say(&format!("[!] /dev/shm could not be made a RAM folder, in SELinux context {}", ctx()));
    }

    // etc/machine-id, once: 32 hex digits from the kernel's random id, 0444.
    let mi = os::etc("machine-id");
    let cur = std::fs::read_to_string(&mi).ok().and_then(|t| t.lines().next().map(String::from)).unwrap_or_default();
    let hex = |s: &str| s.len() == 32 && s.chars().all(|c| c.is_ascii_digit() || ('a'..='f').contains(&c));
    if !hex(&cur) {
        let id: String = std::fs::read_to_string(os::sysp("/proc/sys/kernel/random/uuid")).unwrap_or_default().trim().chars().filter(|c| *c != '-').collect();
        let tmpf = format!("{mi}.new");
        let ok = hex(&id) && std::fs::write(&tmpf, format!("{id}\n")).is_ok() && os::chmod(&tmpf, "444").is_ok() && os::rename(&tmpf, &mi).is_ok();
        if ok {
            say(&format!("[+] {mi}: this system's id, {id}, written once"));
        } else {
            let _ = std::fs::remove_file(&tmpf);
            say(&format!("[!] {mi} could not be written"));
        }
    }

    // One umask for dinit and its services, Linux's own.
    crate::sys::set_umask(0o022);

    // dinit's one environment, as the door builds a session's.
    let e = environ::build(Some(0));
    for w in [&e].iter() { if w.nopath { say("[!] Android's own PATH could not be read: Android's default goes in its place"); } if w.nozygote { say("[!] zygote's environment could not be read, no zygote64 or zygote of init's own or two of one: Android's own variables are left out but PATH"); } }
    let mut env: Vec<(String, String)> = e.words.iter().filter_map(|w| w.split_once('=').map(|(a, b)| (a.to_string(), b.to_string()))).collect();
    env.push(("HOME".into(), format!("{r}/root")));
    env.push(("USER".into(), "root".into()));
    env.push(("LOGNAME".into(), "root".into()));
    env.push(("SHELL".into(), os::bin("sh")));

    // Android's environment for sshd's logins, rewritten at every start: one
    // SetEnv line of every NAME=VALUE that holds for every user alike.
    let all = environ::build(None);
    let mut line = format!("SetEnv PATH=\"{}\"", all.path);
    for w in &all.words {
        let Some((n, v)) = w.split_once('=') else { continue };
        if n == "PATH" { continue; }
        if v.contains('"') || v.contains('\n') {
            eprintln!("[!] initrc: {n} holds a quote or a line break: left out of sshd's environment");
            continue;
        }
        line.push_str(&format!(" {n}=\"{v}\""));
    }
    let s = os::run("sshd");
    let newf = format!("{s}/.android-environ.conf.new");
    let body = format!("# Written by {me} at every start, from Android's own environment:\n# every ssh login's variables, as the door's sessions have them.\n{line}\n");
    let ok = os::mkdir_all(&s).is_ok() && os::chmod(&s, "755").is_ok() && std::fs::write(&newf, body).is_ok() && os::chmod(&newf, "644").is_ok() && os::rename(&newf, &format!("{s}/android-environ.conf")).is_ok();
    if ok {
        say(&format!("[+] sshd's environment for its logins: {s}/android-environ.conf"));
    } else {
        say(&format!("[!] sshd's environment for its logins could not be written to {s}/android-environ.conf"));
    }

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
