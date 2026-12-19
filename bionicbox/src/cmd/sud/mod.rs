//! sud: setuid as a service. dinit runs it as root. It listens on an
//! abstract socket named by the tree's run/sud/socket, @<root>/run/sud/socket:
//! no file, so no file's label stands between a caller's SELinux domain and
//! it (measured on the a53 on 12-16: adb's shell may write no socket file
//! under /data, and reaches an abstract one held by root), and a name of the
//! tree's own, so two trees never meet. A stand-in, su, passwd, doas or
//! login, sends its words, its terminal's kind, its standard input, output
//! and error and its folder, and states its real uid and gid beside them as
//! SCM_CREDENTIALS, which the kernel lets through only from a process that
//! holds them (unix(7)). sud takes the caller's effective numbers and its
//! groups as the kernel took them at its connect, by SO_PEERCRED and
//! SO_PEERGROUPS, and its real numbers from that message, sent by the very
//! process that connected; nothing is read by pid. It starts
//! usr/lib/sud/<name>, a link to the real program, only as the kernel would
//! on a mount without nosuid: root's with the setuid bit, effective and
//! saved uid 0, the real uid the caller's; the setgid bit, the file's group
//! as effective and saved gid; neither, refused. A bit not set leaves that
//! side's effective number the caller's, as the kernel's exec does. The start is ptrace's, before the program's first
//! instruction (ptrace.rs); its environment clean, PATH, TERM and LANG,
//! since the kernel sets no AT_SECURE for it; every signal's handling the
//! default.
//!
//! Contract: sud takes no word; as root only; 1 when it can't listen. Each
//! start answers its stand-in "E <code>", the program's exit code, 128 and
//! the signal when a signal ended it, or "R <why>" when nothing of it ran.
//!
//! What its rig proves, test/kernel-rig.sh, by the kernel itself in a user
//! namespace, cases 1 to 19: each of the stand-ins' cases (cmd/su.rs), the
//! refusals of names with a slash, a dot first or a space, or no link (11),
//! a real uid kept apart from the effective one and a false one refused by
//! the kernel (9), a request sent by another process than the connector
//! refused (10), and each of the three injected calls failed by the kernel ending the
//! start with nothing run and nothing left (12).
//!
//! The protocol, one connection a start: the stand-in's one message,
//! "sud 1", NAME, TERM, then each word, each ended by a zero byte, with four
//! open files beside it, 0, 1, 2 and its folder, and its pid, real uid and
//! real gid as SCM_CREDENTIALS; then lines "K <signal>"
//! from the stand-in, and from sud "R <why>" for a refusal or "E <code>".
mod ptrace;
use crate::environ;
use crate::os;
use crate::sys;
use std::io::{BufRead, BufReader, Write};
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::os::unix::net::{UnixListener, UnixStream};
use std::os::unix::process::CommandExt;

pub fn socket_path() -> String { os::run("sud/socket") }
/// The abstract socket of that name.
pub fn abstract_addr(name: &str) -> std::io::Result<std::os::unix::net::SocketAddr> {
    use std::os::android::net::SocketAddrExt;
    std::os::unix::net::SocketAddr::from_abstract_name(name.as_bytes())
}

fn log(s: &str) {
    eprintln!("sud: {s}");
    #[cfg(feature = "rig")]
    os::log(&format!("sud: {s}"));
}

pub fn main(args: Vec<String>) -> i32 {
    if let Some(a) = args.first() {
        eprintln!("sud: no word {a} here: sud takes none; dinit starts it");
        return 2;
    }
    if sys::uid() != 0 {
        eprintln!("sud: as root only: dinit starts it as root");
        return 1;
    }
    // An abstract socket, its name the tree's run/sud/socket: no file, so
    // no label of a file stands between a caller's domain and it (measured
    // on the a53, 12-16 08:4x: adb's shell may write no socket file under
    // /data, and reaches an abstract one held by root); the name is the
    // tree's own, so two trees never meet. Anyone may take a free abstract
    // name, so a stand-in sends nothing to a holder that is not root.
    let sock = socket_path();
    let l = match abstract_addr(&sock).and_then(|a| UnixListener::bind_addr(&a)) {
        Ok(l) => l,
        Err(e) => { eprintln!("sud: the socket @{sock} could not be listened on: {e}"); return 1; }
    };
    // every sender's numbers come with its request, stated or, if it
    // states none, its real ones as the kernel adds them
    if let Err(e) = sys::pass_creds(l.as_raw_fd()) { eprintln!("sud: the socket @{sock} can't take its callers' numbers: {e}"); return 1; }
    // each start's handler is reaped by the kernel
    sys::set_signal(17, sys::SIG_IGN);
    log(&format!("listening on @{sock}"));
    for c in l.incoming() {
        let Ok(c) = c else { continue };
        match sys::do_fork() {
            Ok(0) => {
                sys::set_signal(17, sys::SIG_DFL);
                drop(l);
                let code = handle(c);
                sys::exit_now(code);
            }
            Ok(_) => drop(c),
            Err(e) => log(&format!("a start could not be handed on: {e}")),
        }
    }
    0
}

fn refuse(c: &mut UnixStream, why: &str) -> i32 {
    log(&format!("refused: {why}"));
    let _ = writeln!(c, "R {why}");
    1
}

fn handle(mut c: UnixStream) -> i32 {
    let mut buf = vec![0u8; 65536];
    if let Err(e) = sys::pass_creds(c.as_raw_fd()) { return refuse(&mut c, &format!("the caller's numbers can't be taken: {e}")); }
    let (n, fds, cred) = match sys::recv_with_fds(c.as_raw_fd(), &mut buf, 4) {
        Ok(x) => x,
        Err(e) => return refuse(&mut c, &format!("no request: {e}")),
    };
    let fds: Vec<OwnedFd> = fds.into_iter().map(|f| unsafe { OwnedFd::from_raw_fd(f) }).collect();
    if fds.len() != 4 { return refuse(&mut c, "a request comes with four open files: 0, 1, 2 and its folder"); }
    let words: Vec<String> = buf[..n].split(|b| *b == 0).map(|w| String::from_utf8_lossy(w).into_owned()).collect();
    if words.len() < 3 || words[0] != "sud 1" { return refuse(&mut c, "no request of this sud's kind"); }
    let name = words[1].clone();
    let term = words[2].clone();
    // the trailing zero leaves one empty word at the end
    let args: Vec<String> = words[3..words.len().saturating_sub(1)].to_vec();

    // the caller, as the kernel took it at its connect: its effective
    // numbers by SO_PEERCRED, its groups by SO_PEERGROUPS; its real ones as
    // it stated them in its request, the kernel's check on them. The two
    // come from one process: the request's sender is the connector, so a
    // socket handed to another process brings a refusal, and a pid seen in
    // no namespace of sud's, 0 to both, never counts as the same one.
    let (pid, puid, pgid) = match sys::peer(c.as_raw_fd()) {
        Ok(x) => x,
        Err(e) => return refuse(&mut c, &format!("the caller can't be read: {e}")),
    };
    let groups = match sys::peer_groups(c.as_raw_fd()) {
        Ok(g) => g,
        Err(e) => return refuse(&mut c, &format!("the caller's groups can't be read: {e}")),
    };
    let Some((spid, ruid, rgid)) = cred else { return refuse(&mut c, "no numbers came with the request") };
    if pid == 0 { return refuse(&mut c, "the caller is in a pid namespace sud can't see"); }
    if spid != pid { return refuse(&mut c, &format!("the request came from pid {spid}, not from {pid}, the process that connected")); }

    // the program: usr/lib/sud/<name>, by the kernel's own rule
    if !crate::users::plain_name(&name) { return refuse(&mut c, &format!("'{name}' is no plain name")); }
    let path = os::lib(&format!("sud/{name}"));
    let m = match std::fs::metadata(&path) {
        Ok(m) => m,
        Err(_) => return refuse(&mut c, &format!("{name} is no program sud starts: {path} is not there")),
    };
    use std::os::unix::fs::{MetadataExt, PermissionsExt};
    let mode = m.permissions().mode();
    if !m.is_file() || m.uid() != 0 || mode & 0o6000 == 0 || mode & 0o111 == 0 {
        return refuse(&mut c, &format!("{name} is no program sud starts: {path} is not root's with the setuid or setgid bit"));
    }
    let id = ptrace::Ids {
        ruid,
        euid: if mode & 0o4000 != 0 { 0 } else { puid },
        rgid,
        egid: if mode & 0o2000 != 0 { m.gid() } else { pgid },
        groups,
    };

    // a clean environment, built here
    let mut env: Vec<(String, String)> = vec![("PATH".into(), environ::build(None).path), ("LANG".into(), "C.UTF-8".into())];
    if !term.is_empty() && term.chars().all(|c| c.is_ascii_alphanumeric() || "-_.+".contains(c)) { env.push(("TERM".into(), term)); }

    let mut it = fds.into_iter();
    let (f0, f1, f2, cwd) = (it.next().unwrap(), it.next().unwrap(), it.next().unwrap(), it.next().unwrap());
    let cwdfd = cwd.as_raw_fd();
    let mut cmd = std::process::Command::new(&path);
    cmd.arg0(&name).args(&args).env_clear().envs(env).stdin(f0).stdout(f1).stderr(f2);
    unsafe {
        cmd.pre_exec(move || {
            // every signal's handling back to the default: a program starts
            // as a fresh login's would, never with sud's own
            for sg in 1..32 { if sg != sys::SIGKILL && sg != 19 { sys::set_signal(sg, sys::SIG_DFL); } }
            sys::change_dir_fd(cwdfd)?;
            ptrace::traceme()
        });
    }
    let child = match cmd.spawn() {
        Ok(ch) => ch,
        Err(e) => return refuse(&mut c, &format!("{name} could not be started: {e}")),
    };
    drop(cwd);
    let p = child.id() as sys::pid_t;
    match ptrace::set_ids(p, &id) {
        Ok(line) => log(&format!("{name} for uid {ruid}, pid {p}: {line}")),
        Err(e) => {
            let _ = sys::wait(p, 0);
            return refuse(&mut c, &format!("the start of {name} failed, nothing of it ran: {e}"));
        }
    }

    // the signals the stand-in hands on, until the program ends
    let _ = c.set_read_timeout(Some(std::time::Duration::from_millis(100)));
    let mut rd = BufReader::new(c.try_clone().expect("a socket's copy"));
    let mut open = true;
    loop {
        if let Ok((q, st)) = sys::wait(p, 1 /* WNOHANG */) {
            if q == p {
                let code = if st & 0x7f == 0 { (st >> 8) & 0xff } else { 128 + (st & 0x7f) };
                let _ = writeln!(c, "E {code}");
                return 0;
            }
        }
        if !open { std::thread::sleep(std::time::Duration::from_millis(100)); continue; }
        let mut l = String::new();
        match rd.read_line(&mut l) {
            Ok(0) => {
                // the stand-in is gone: its program gets the hangup a closed
                // terminal would give it
                let _ = sys::send_signal(p, 1);
                open = false;
            }
            Ok(_) => {
                if let Some(s) = l.trim().strip_prefix("K ").and_then(|s| s.parse::<i32>().ok()) {
                    if [1, 2, 3, 15].contains(&s) { let _ = sys::send_signal(p, s); }
                }
            }
            Err(_) => {}
        }
    }
}
