//! sud: setuid as a service. dinit runs it as root. It listens on an
//! abstract socket named by the tree's run/sud/socket, @<root>/run/sud/socket:
//! no file, so no file's label stands between a caller's SELinux domain and
//! it (measured on the a53 on 12-16: adb's shell may write no socket file
//! under /data, and reaches an abstract one held by root), and a name of the
//! tree's own, so two trees never meet. A stand-in, su, passwd, doas or
//! login, sends its words, its terminal's kind and its umask, its standard
//! input, output and error, its folder and, when it has a terminal, a new one
//! for the program, and states its real uid and gid beside them as
//! SCM_CREDENTIALS, which the kernel lets through only from a process that
//! holds them (unix(7)). sud takes the caller's effective numbers and its
//! groups as the kernel took them at its connect, by SO_PEERCRED and
//! SO_PEERGROUPS, and its real numbers from that message, sent by the very
//! process that connected; nothing is read by pid. Linux before 4.13 keeps no
//! groups with a socket: there the caller sends its own status file open, and
//! sud reads them in it (request.rs). It starts
//! usr/lib/sud/<name>, a link to the real program, only as the kernel would
//! on a mount without nosuid: root's with the setuid bit, effective and
//! saved uid 0, the real uid the caller's; the setgid bit, the file's group
//! as effective and saved gid; neither, refused. A bit not set leaves that
//! side's effective number the caller's, as the kernel's exec does.
//!
//! A start is a process of its own, its parts beside this file: request.rs
//! reads and checks what is asked; start.rs forks and execs the program, held
//! by ptrace until ptrace.rs has made its ids the caller's, before its first
//! instruction; watch.rs stays with it to its end. The program's environment
//! is clean, PATH, TERM and LANG, since the kernel sets no AT_SECURE for it;
//! every signal's handling is the default. The process leads a session of its
//! own, so an end of sud, for an upgrade, ends no start; the program's
//! terminal, when it has one, is that session's.
//!
//! It also has dinit end the services when the phone goes down, restart.rs:
//! here, since sud is what the base always has running.
//!
//! Contract: sud takes no word; as root only; 1 when it can't listen.
//!
//! The words of a connection, one start each. The stand-in's: its request
//! (request.rs), then a line for each event: "K <signal>", a signal its own
//! process got; "F" and "B", its terminal is in front or behind by now, let
//! the program go on there. sud's: "R <why>" when nothing of it ran; "S
//! <signal>", the program was stopped; "T <signal>", then "E <code>", when a
//! signal ended it, the code 128 and the signal; "E <code>" when it ended.
//!
//! What its rig proves, test/kernel-rig.sh, by the kernel itself in a user
//! namespace: cases 1 to 19, each of the stand-ins' cases (cmd/su.rs), the
//! refusals of names with a slash, a dot first or a space, or no link (11),
//! a real uid kept apart from the effective one and a false one refused by
//! the kernel (9), a request sent by another process than the connector
//! refused (10), and each of the three injected calls failed by the kernel
//! ending the start with nothing run and nothing left (12); from 29 on, the
//! terminal, each case held to the kernel's own setuid start of the same
//! program; from 64 on, a restart heard.
mod ptrace;
mod request;
mod restart;
mod start;
mod watch;
use crate::os;
use crate::sys;
use crate::sys::event::{self, IN};
use std::io::Write;
use std::os::fd::AsRawFd;
use std::os::unix::net::{UnixListener, UnixStream};

/// What a request opens with: its form's name and number.
pub const KIND: &str = "sud 2";

pub fn socket_path() -> String { os::run("sud/socket") }
/// The abstract socket of that name.
pub fn abstract_addr(name: &str) -> std::io::Result<std::os::unix::net::SocketAddr> {
    use std::os::android::net::SocketAddrExt;
    std::os::unix::net::SocketAddr::from_abstract_name(name.as_bytes())
}

/// A line to sud's log. A start outlives sud, and so its log: a line that
/// finds none is dropped.
fn log(s: &str) {
    let _ = writeln!(std::io::stderr(), "sud: {s}");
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
    sys::set_signal(event::SIGCHLD, sys::SIG_IGN);
    let mut restart = restart::Restart::listen();
    log(&format!("listening on @{sock}"));
    loop {
        let [asked, down] = event::wait_for([(l.as_raw_fd(), IN), (restart.fd(), IN)]);
        if down != 0 { restart.heard(); }
        if asked == 0 { continue; }
        let Ok((c, _)) = l.accept() else { continue };
        match sys::do_fork() {
            Ok(0) => {
                sys::set_signal(event::SIGCHLD, sys::SIG_DFL);
                drop((l, restart));
                let code = handle(c);
                sys::exit_now(code);
            }
            Ok(_) => drop(c),
            Err(e) => log(&format!("a start could not be handed on: {e}")),
        }
    }
}

fn refuse(c: &mut UnixStream, why: &str) -> i32 {
    log(&format!("refused: {why}"));
    let _ = writeln!(c, "R {why}");
    1
}

/// One start, in a process of its own.
fn handle(mut c: UnixStream) -> i32 {
    // dinit ends sud by a signal to its whole group: this start is not in it
    if let Err(e) = sys::new_session() { return refuse(&mut c, &format!("no session of its own: {e}")); }
    let r = match request::read(&c) {
        Ok(r) => r,
        Err(why) => return refuse(&mut c, &why),
    };
    if let Some((t, _)) = &r.tty {
        // the caller holds the terminal's other side, and with it its keys
        // and its hangup: none of them may end or stop this process
        for s in [event::SIGHUP, event::SIGINT, event::SIGQUIT, event::SIGTSTP, event::SIGTTIN, event::SIGTTOU] { sys::set_signal(s, sys::SIG_IGN); }
        if let Err(e) = sys::tty::take(t.as_raw_fd()) { return refuse(&mut c, &format!("the terminal handed over can't be the program's: {e}")); }
    }
    let ends = match event::Signals::hold(&[event::SIGCHLD]) {
        Ok(s) => s,
        Err(e) => return refuse(&mut c, &format!("its program's end can't be waited for: {e}")),
    };
    let p = match start::start(&r) {
        Ok((p, line)) => { log(&format!("{} for uid {}, pid {p}: {line}", r.name, r.ids.ruid)); p }
        Err(e) => return refuse(&mut c, &format!("the start of {} failed, nothing of it ran: {e}", r.name)),
    };
    // of the open files only the terminal is this process's business now
    let request::Request { tty, files, .. } = r;
    drop(files);
    watch::Watch { c, ends, p, tty: tty.map(|(t, _)| t) }.run();
    0
}
