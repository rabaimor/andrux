//! A stand-in: this program by a link in sud's folder, usr/lib/sud/su, passwd,
//! doas, login or another's name, for whoever calls from outside the tree's own
//! mount, adb's shell or an app, where the kernel starts no setuid program. It
//! stands for the stock program of its name in the tree's bin. Inside, nobody
//! needs it: the kernel starts that program itself.
//!
//! Contract: run by root, it starts the program itself, as a setuid file run by
//! root changes nothing, the caller's environment kept. Run by anyone else, it
//! asks sud, at the abstract socket @<root>/run/sud/socket and only when that
//! socket's holder is root, to start it as the kernel would start a setuid
//! file: its words, umask, standard input, output and error and its folder
//! handed over. With a terminal the program gets one of its own in its place,
//! as sudo's and run0's do, a pair this process opens and stands behind: keys,
//! size, Ctrl+C, Ctrl+Z, fg and bg work as with a setuid file, and what the
//! program leaves running loses that terminal with it. SIGHUP, SIGINT,
//! SIGQUIT, SIGTERM and SIGTSTP to this process are passed on, one it came with
//! ignored is not. It ends as the program does, by its exit code or by its
//! signal, or 1 with one line saying why nothing ran: sud not answering, the
//! socket not root's, or sud's refusal.
//!
//! What its rig proves, test/kernel-rig.sh: uid 2000 with groups 1015 and 3003
//! reaches a setuid program as real 2000, effective and saved 0, those groups
//! (1), a setgid one with the file's group (2); neither bit or not root's,
//! refused (3, 4); only LANG, PATH and TERM reach it (5); its input, folder and
//! exit code are the caller's (1, 6); SIGINT goes on (7), and its end hangs the
//! program up (8); a caller whose real and effective numbers differ, or whose
//! pid is taken over, gains nothing (9, 10); each injected call failed ends the
//! start with nothing run (12); root starts it directly, and never this program
//! once more (13); sud gone, said (14); a holder of the socket that is not
//! root, sent nothing (14); stock busybox su lets 2000 in as sys by sys's
//! password and refuses a wrong one (15, 16, 19), and its passwd changes the
//! caller's own alone (17, 18); on a terminal, each case the same to the byte as
//! the kernel's own setuid start of the same program: its size, keys, stops,
//! pipes, a megabyte each way, its end and the terminal's (29 to 50), and stock
//! su's and login's shell with its jobs (55).
//!
//! Here the request to sud; term.rs is the caller's terminal, relay.rs what
//! passes between it and the program until its end.
mod relay;
mod term;
use crate::cmd::sud;
use crate::os;
use crate::sys;
use relay::{End, Relay};
use std::ffi::OsString;
use std::io::Write;
use std::os::fd::AsRawFd;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::net::UnixStream;
use std::os::unix::process::CommandExt;

/// A line to the error output, which may be a terminal gone by now.
fn say(name: &str, s: &str) -> i32 {
    let _ = writeln!(std::io::stderr(), "{name}: {s}");
    1
}

/// The request, cmd/sud/request.rs's: its length, the name, what goes with
/// it, one field a word, an empty one, then the program's words, each ended
/// by a zero byte.
fn request(name: &str, args: &[OsString], front: Option<bool>, status: bool) -> Vec<u8> {
    let mask = sys::set_umask(0o077);
    sys::set_umask(mask);
    let mut fields = vec![name.to_string(), format!("UMASK={mask:o}")];
    if let Ok(t) = std::env::var("TERM") { fields.push(format!("TERM={t}")); }
    if let Some(f) = front { fields.push(format!("TTY={}", if f { "front" } else { "back" })); }
    if status { fields.push("STATUS=last".into()); }
    fields.push(String::new());
    let mut body = vec![];
    for w in fields.iter().map(|f| f.as_bytes()).chain(args.iter().map(|a| a.as_bytes())) {
        body.extend_from_slice(w);
        body.push(0);
    }
    let mut msg = format!("{}\0{}\0", sud::KIND, body.len()).into_bytes();
    msg.append(&mut body);
    msg
}

/// Whether a path leads to this very program.
fn own(path: &str) -> bool {
    use std::os::unix::fs::MetadataExt;
    let at = |p: &str| std::fs::metadata(p).map(|m| (m.dev(), m.ino())).ok();
    at(path).is_some_and(|a| Some(a) == at("/proc/self/exe"))
}

pub fn run(name: &str, args: Vec<OsString>) -> i32 {
    let path = os::bin(name);
    if sys::uid() == 0 {
        // a link to this program there, as older packages have it, would start
        // it for ever
        if own(&path) { return say(name, &format!("{path} is this stand-in itself, no program: nothing was started")); }
        let e = std::process::Command::new(&path).arg0(name).args(&args).exec();
        return say(name, &format!("{path} could not be started: {e}"));
    }
    let sock = sud::socket_path();
    let c = match sud::abstract_addr(&sock).and_then(|a| UnixStream::connect_addr(&a)) {
        Ok(c) => c,
        Err(e) => return say(name, &format!("sud does not answer at @{sock}: {e}; as root: dinitctl start sud")),
    };
    // an abstract name is anyone's to take: its holder must be root's sud
    match sys::peer(c.as_raw_fd()) {
        Ok((_, 0, _)) => {}
        Ok((pid, u, _)) => return say(name, &format!("@{sock} is held by uid {u}, pid {pid}, not root's sud: nothing was sent")),
        Err(e) => return say(name, &format!("the holder of @{sock} can't be read: {e}; nothing was sent")),
    }
    // the folder by O_PATH: it needs no right to read it, only to be in it,
    // as a setuid program keeps a folder its caller may enter but not list
    let opath = || { use std::os::unix::fs::OpenOptionsExt; std::fs::OpenOptions::new().read(true).custom_flags(sys::O_PATH).open(".") };
    let Ok(cwd) = opath().or_else(|_| std::fs::File::open("/")) else { return say(name, "no folder to start in") };

    // the signals first: from here on none ends this process between the
    // terminal's change and its way back
    let mut term = term::Term::open();
    let held = match relay::hold(term.is_some()) {
        Ok(h) => h,
        Err(e) => return say(name, &format!("its signals can't be held: {e}")),
    };
    let mut fds = term.as_ref().map_or([0, 1, 2], |t| t.files()).to_vec();
    fds.push(cwd.as_raw_fd());
    fds.extend(term.as_ref().and_then(|t| t.side.as_ref()).map(|s| s.as_raw_fd()));
    // Linux before 4.13 can't tell sud this process's groups: there its own
    // status file goes along, open, for request.rs to read them in
    let old = matches!(sys::peer_groups(c.as_raw_fd()), Err(e) if sys::no_such_option(&e));
    let status = if old { std::fs::File::open(os::sysp("/proc/self/status")).ok() } else { None };
    fds.extend(status.as_ref().map(|s| s.as_raw_fd()));
    // raw before the program can ask for a password
    let front = term.as_mut().map(|t| t.look());
    // its real numbers stated beside the request, which the kernel lets
    // through only if this process holds them: sud gives them to the
    // program as its real ones, as a setuid start keeps its caller's
    let me = Some((sys::pid(), sys::uid(), sys::gid()));
    if let Err(e) = sys::send_with_fds(c.as_raw_fd(), &request(name, &args, front, status.is_some()), &fds, me) {
        if let Some(t) = &mut term { t.back(); }
        return say(name, &format!("sud could not be asked: {e}"));
    }
    drop((cwd, status));
    if let Some(t) = &mut term { t.side = None; }
    match Relay::new(c, held, term).run() {
        End::Code(n) => n,
        End::Signal(n, whole_group) => sys::event::end_by(n, whole_group),
        End::Refused(why) => say(name, &why),
        End::Lost => say(name, "sud ended the start with no exit code"),
    }
}
