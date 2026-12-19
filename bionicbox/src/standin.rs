//! The part the four stand-ins share, su, passwd, doas and login; each
//! command's own module, cmd/<name>.rs, holds its contract and its rig.
use crate::os;
use crate::cmd::sud;
use crate::sys;
use std::io::{BufRead, BufReader, Write};
use std::os::fd::AsRawFd;
use std::os::unix::net::UnixStream;
use std::os::unix::process::CommandExt;
use std::sync::atomic::{AtomicI32, Ordering};

static SIG: AtomicI32 = AtomicI32::new(0);
extern "C" fn caught(s: i32) { SIG.store(s, Ordering::SeqCst); }

pub fn run(name: &str, args: Vec<String>) -> i32 {
    let path = os::lib(&format!("sud/{name}"));
    if sys::uid() == 0 {
        let e = std::process::Command::new(&path).arg0(name).args(&args).exec();
        eprintln!("{name}: {path} could not be started: {e}");
        return 1;
    }
    let sock = sud::socket_path();
    let mut c = match sud::abstract_addr(&sock).and_then(|a| UnixStream::connect_addr(&a)) {
        Ok(c) => c,
        Err(e) => {
            eprintln!("{name}: sud does not answer at @{sock}: {e}; as root: dinitctl start sud");
            return 1;
        }
    };
    // an abstract name is anyone's to take: its holder must be root's sud
    match sys::peer(c.as_raw_fd()) {
        Ok((_, 0, _)) => {}
        Ok((pid, u, _)) => { eprintln!("{name}: @{sock} is held by uid {u}, pid {pid}, not root's sud: nothing was sent"); return 1; }
        Err(e) => { eprintln!("{name}: the holder of @{sock} can't be read: {e}; nothing was sent"); return 1; }
    }
    let term = std::env::var("TERM").unwrap_or_default();
    let mut msg: Vec<u8> = vec![];
    for w in ["sud 1", name, &term].iter().map(|s| s.to_string()).chain(args.into_iter()) {
        msg.extend_from_slice(w.as_bytes());
        msg.push(0);
    }
    // the folder by O_PATH: it needs no right to read it, only to be in it,
    // as a setuid program keeps a folder its caller may enter but not list
    let opath = || { use std::os::unix::fs::OpenOptionsExt; std::fs::OpenOptions::new().read(true).custom_flags(sys::O_PATH).open(".") };
    let cwd = opath().or_else(|_| std::fs::File::open("/"));
    let Ok(cwd) = cwd else { eprintln!("{name}: no folder to start in"); return 1 };
    // its real numbers stated beside the request, which the kernel lets
    // through only if this process holds them: sud gives them to the
    // program as its real ones, as a setuid start keeps its caller's
    let me = Some((sys::pid(), sys::uid(), sys::gid()));
    if let Err(e) = sys::send_with_fds(c.as_raw_fd(), &msg, &[0, 1, 2, cwd.as_raw_fd()], me) {
        eprintln!("{name}: sud could not be asked: {e}");
        return 1;
    }
    drop(cwd);
    for s in [1, 2, 3, 15] { sys::set_signal(s, caught as extern "C" fn(i32) as usize); }
    let _ = c.set_read_timeout(Some(std::time::Duration::from_millis(100)));
    let mut rd = BufReader::new(c.try_clone().expect("a socket's copy"));
    loop {
        let s = SIG.swap(0, Ordering::SeqCst);
        if s != 0 { let _ = writeln!(c, "K {s}"); }
        let mut l = String::new();
        match rd.read_line(&mut l) {
            Ok(0) => { eprintln!("{name}: sud ended the start with no exit code"); return 1; }
            Ok(_) => {
                let l = l.trim_end();
                if let Some(code) = l.strip_prefix("E ") { return code.parse().unwrap_or(1); }
                if let Some(why) = l.strip_prefix("R ") { eprintln!("{name}: {why}"); return 1; }
            }
            Err(_) => {}
        }
    }
}
