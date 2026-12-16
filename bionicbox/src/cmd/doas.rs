//! doas: the stand-in for the stock doas that usr/lib/sud/doas names,
//! from its own package: running a command as another user by doas.conf.
//!
//! Contract: run by root, it starts usr/lib/sud/doas itself, as a setuid file
//! run by root changes nothing, the caller's environment kept. Run by anyone
//! else, it asks sud, at the abstract socket @<root>/run/sud/socket and only
//! when that socket's holder is root, to start usr/lib/sud/doas as the kernel
//! would start a setuid file: its words, terminal, standard input, output
//! and error and its folder handed over; the signals its terminal sends,
//! SIGHUP, SIGINT, SIGQUIT and SIGTERM, passed on. It ends with the
//! program's exit code, or 1 with one line saying why nothing ran: sud not
//! answering, the socket not root's, or sud's refusal.
//!
//! What its rig proves: the start is su's, test/kernel-rig.sh; no case runs a
//! stock doas yet, the base shipping none.

pub fn main(args: Vec<String>) -> i32 {
    crate::standin::run("doas", args)
}
