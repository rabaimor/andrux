//! The stand-ins, su, passwd, doas and login: each asks sud to start the
//! stock program of its name as the kernel would start a setuid file. Run by
//! root, a stand-in starts it itself, as a setuid file run by root changes
//! nothing. The signals its terminal sends it go on to the program; it ends
//! with the program's exit code.
use crate::os;
use crate::sud;
use crate::sys;
use std::io::{BufRead, BufReader, Write};
use std::os::fd::AsRawFd;
use std::os::unix::net::UnixStream;
use std::os::unix::process::CommandExt;
use std::sync::atomic::{AtomicI32, Ordering};

static SIG: AtomicI32 = AtomicI32::new(0);
extern "C" fn caught(s: i32) { SIG.store(s, Ordering::SeqCst); }

pub fn main(name: &str, args: Vec<String>) -> i32 {
    let path = os::lib(&format!("sud/{name}"));
    if sys::uid() == 0 {
        let e = std::process::Command::new(&path).arg0(name).args(&args).exec();
        eprintln!("{name}: {path} could not be started: {e}");
        return 1;
    }
    let sock = sud::socket_path();
    let mut c = match UnixStream::connect(&sock) {
        Ok(c) => c,
        Err(e) => {
            eprintln!("{name}: sud does not answer at {sock}: {e}; as root: dinitctl start sud");
            return 1;
        }
    };
    let term = std::env::var("TERM").unwrap_or_default();
    let mut msg: Vec<u8> = vec![];
    for w in ["sud 1", name, &term].iter().map(|s| s.to_string()).chain(args.into_iter()) {
        msg.extend_from_slice(w.as_bytes());
        msg.push(0);
    }
    let cwd = std::fs::File::open(".").or_else(|_| std::fs::File::open("/"));
    let Ok(cwd) = cwd else { eprintln!("{name}: no folder to start in"); return 1 };
    if let Err(e) = sys::send_with_fds(c.as_raw_fd(), &msg, &[0, 1, 2, cwd.as_raw_fd()]) {
        eprintln!("{name}: sud could not be asked: {e}");
        return 1;
    }
    drop(cwd);
    for s in [1, 2, 3, 15] { sys::set_signal(s, caught as usize); }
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
