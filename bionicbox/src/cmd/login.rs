//! login: the stand-in for the stock login that usr/lib/sud/login names,
//! busybox's by default: a login by name and password on a terminal.
//!
//! Contract: run by root, it starts usr/lib/sud/login itself, as a setuid file
//! run by root changes nothing, the caller's environment kept. Run by anyone
//! else, it asks sud, at the abstract socket @<root>/run/sud/socket and only
//! when that socket's holder is root, to start usr/lib/sud/login as the kernel
//! would start a setuid file: its words, terminal, standard input, output
//! and error and its folder handed over; the signals its terminal sends,
//! SIGHUP, SIGINT, SIGQUIT and SIGTERM, passed on. It ends with the
//! program's exit code, or 1 with one line saying why nothing ran: sud not
//! answering, the socket not root's, or sud's refusal.
//!
//! What its rig proves: the start is su's, test/kernel-rig.sh; no case runs
//! login itself yet.

pub fn main(args: Vec<String>) -> i32 {
    crate::standin::run("login", args)
}
