//! passwd: the stand-in for the stock passwd that usr/lib/sud/passwd
//! names, busybox's by default: a user changing its own password.
//!
//! Contract: run by root, it starts usr/lib/sud/passwd itself, as a setuid file
//! run by root changes nothing, the caller's environment kept. Run by anyone
//! else, it asks sud, at the abstract socket @<root>/run/sud/socket and only
//! when that socket's holder is root, to start usr/lib/sud/passwd as the kernel
//! would start a setuid file: its words, terminal, standard input, output
//! and error and its folder handed over; the signals its terminal sends,
//! SIGHUP, SIGINT, SIGQUIT and SIGTERM, passed on. It ends with the
//! program's exit code, or 1 with one line saying why nothing ran: sud not
//! answering, the socket not root's, or sud's refusal.
//!
//! What its rig proves, test/kernel-rig.sh: everything su's cases prove of the
//! start, the same code; and stock busybox passwd run by sys changes sys's
//! own password, shadow staying root's 0600 (17), and refuses root's (18).

pub fn main(args: Vec<String>) -> i32 {
    crate::standin::run("passwd", args)
}
