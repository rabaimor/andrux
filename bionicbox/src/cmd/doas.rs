//! doas: the stand-in for the stock doas that usr/lib/sud/doas names,
//! from its own package: running a command as another user by doas.conf.
//!
//! Contract: run by root, it starts usr/lib/sud/doas itself, as a setuid file
//! run by root changes nothing, the caller's environment kept. Run by anyone
//! else, it asks sud, at the abstract socket @<root>/run/sud/socket and only
//! when that socket's holder is root, to start usr/lib/sud/doas as the kernel
//! would start a setuid file: its words, umask, standard input, output and
//! error and its folder handed over. With a terminal the program gets one of
//! its own in its place, as sudo's and run0's do, a pair this process opens
//! and stands behind: keys, size, Ctrl+C, Ctrl+Z, fg and bg work as with a
//! setuid file, and what the program leaves running loses that terminal with
//! it. SIGHUP, SIGINT, SIGQUIT, SIGTERM and SIGTSTP to this process are passed
//! on, one it came with ignored is not. It ends as the program does, by its
//! exit code or by its signal, or 1 with one line saying why nothing ran: sud
//! not answering, the socket not root's, or sud's refusal.
//!
//! What its rig proves: the start is su's, test/kernel-rig.sh; no case runs a
//! stock doas yet, the base shipping none.

pub fn main(args: Vec<std::ffi::OsString>) -> i32 {
    crate::standin::run("doas", args)
}
