//! passwd: the stand-in for the stock passwd that usr/lib/sud/passwd
//! names, busybox's by default: a user changing its own password.
//!
//! Contract: run by root, it starts usr/lib/sud/passwd itself, as a setuid file
//! run by root changes nothing, the caller's environment kept. Run by anyone
//! else, it asks sud, at the abstract socket @<root>/run/sud/socket and only
//! when that socket's holder is root, to start usr/lib/sud/passwd as the kernel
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
//! What its rig proves, test/kernel-rig.sh: everything su's cases prove of the
//! start, the same code; and stock busybox passwd run by sys changes sys's
//! own password, shadow staying root's 0600 (17), and refuses root's (18).

pub fn main(args: Vec<std::ffi::OsString>) -> i32 {
    crate::standin::run("passwd", args)
}
