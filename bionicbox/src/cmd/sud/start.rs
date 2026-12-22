//! The start: sud's own fork, the program exec'd as full root and held there
//! until its ids are the caller's.
//!
//! Until the three calls of ptrace.rs have run, the program is full root, and
//! a tracer that ends lets what it traced go on: a su with real uid 0, which
//! asks for no password. So the kernel kills the program with this process at
//! every moment up to then, by two guards that overlap: from the child's first
//! steps its parent's end is its own, PR_SET_PDEATHSIG, and it stops itself
//! before its exec; there PTRACE_O_EXITKILL is set, and only under that one
//! does it clear the first, which would end the program with sud's process
//! for good. Command can't do this: it is back only after the exec.
use super::ptrace;
use super::request::Request;
use crate::environ;
use crate::sys::{self, event, pid_t, tty};
use std::ffi::{CString, OsStr, OsString};
use std::io;
use std::os::fd::AsRawFd;
use std::os::raw::c_char;

/// The kernel rig's build waits here while a file run/sud/hold-<at> is there,
/// and says so by held-<at>, so that a signal, a hangup or a kill comes at
/// that very step.
pub fn hold(_at: &str) {
    #[cfg(feature = "kfault")]
    while std::path::Path::new(&crate::os::run(&format!("sud/hold-{_at}"))).exists() {
        let _ = std::fs::write(crate::os::run(&format!("sud/held-{_at}")), "");
        std::thread::sleep(std::time::Duration::from_millis(5));
    }
}

/// The child, from its fork to the exec: each step before the next. It ends
/// with the errno of a step that failed.
fn child(me: pid_t, r: &Request, path: &CString, argv: &[*const c_char], envp: &[*const c_char]) -> io::Error {
    let steps = || -> io::Result<()> {
        // a group of its own, first: no key of the caller's reaches it there,
        // and a kill of its own whole group never meets sud's process
        sys::new_group()?;
        // every signal's handling back to the default and none held back: a
        // program starts as a fresh login's would, never with sud's own
        for s in 1..32 { if s != sys::SIGKILL && s != event::SIGSTOP { sys::set_signal(s, sys::SIG_DFL); } }
        event::hold_none()?;
        hold("fork");
        sys::at_parents_end(sys::SIGKILL)?;
        // a parent gone before that line sends nothing
        if sys::parent() != me { return Err(io::Error::from_raw_os_error(sys::c::ESRCH)); }
        for (k, f) in r.files[..3].iter().enumerate() { sys::dup_onto(f.as_raw_fd(), k as i32); }
        sys::set_umask(r.umask);
        sys::change_dir_fd(r.files[3].as_raw_fd())?;
        hold("trace");
        ptrace::traceme()?;
        sys::send_signal(sys::pid(), event::SIGSTOP)?;
        // let go on by sud, PTRACE_O_EXITKILL set
        sys::at_parents_end(0)
    };
    match steps() {
        Ok(()) => sys::exec_ptrs(path, argv, envp),
        Err(e) => e,
    }
}

/// The program started, its ids the caller's; its pid and the line ptrace.rs
/// says of it. An error: nothing of it ran, and nothing is left.
pub fn start(r: &Request) -> io::Result<(pid_t, String)> {
    let mut env: Vec<OsString> = vec![format!("PATH={}", environ::build(None).path).into(), "LANG=C.UTF-8".into()];
    if !r.term.is_empty() { env.push(format!("TERM={}", r.term).into()); }
    let env = sys::c_words(env.iter().map(|w| w.as_os_str()))?;
    let argv = sys::c_words(std::iter::once(OsStr::new(&r.name)).chain(r.words.iter().map(|w| w.as_os_str())))?;
    let path = sys::cs(&r.path);
    let (ap, ep) = (sys::pointers(&argv), sys::pointers(&env));
    let me = sys::pid();
    let p = sys::do_fork()?;
    if p == 0 {
        let e = child(me, r, &path, &ap, &ep);
        sys::exit_now(e.raw_os_error().unwrap_or(sys::c::EINVAL));
    }
    let done = (|| {
        ptrace::stopped(p, event::SIGSTOP)?;
        hold("stop");
        ptrace::guard(p)?;
        ptrace::stopped(p, sys::SIGTRAP)?;
        hold("exec");
        let line = ptrace::set_ids(p, &r.ids)?;
        // in front only now: until here no key of the caller's reaches it
        if let Some((t, true)) = &r.tty { tty::set_front(t.as_raw_fd(), p)?; }
        hold("go");
        ptrace::let_go(p)?;
        Ok(line)
    })();
    match done {
        Ok(line) => Ok((p, line)),
        Err(e) => {
            ptrace::kill(p);
            let _ = sys::wait(p, 0);
            Err(e)
        }
    }
}
