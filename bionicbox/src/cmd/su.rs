//! su: the stand-in for the stock su of the package that ships
//! usr/lib/sud/su, busybox's by default: becoming another user by its password.
//!
//! Contract: run by root, it starts usr/lib/sud/su itself, as a setuid file
//! run by root changes nothing, the caller's environment kept. Run by anyone
//! else, it asks sud, at the abstract socket @<root>/run/sud/socket and only
//! when that socket's holder is root, to start usr/lib/sud/su as the kernel
//! would start a setuid file: its words, terminal, standard input, output
//! and error and its folder handed over; the signals its terminal sends,
//! SIGHUP, SIGINT, SIGQUIT and SIGTERM, passed on. It ends with the
//! program's exit code, or 1 with one line saying why nothing ran: sud not
//! answering, the socket not root's, or sud's refusal.
//!
//! What its rig proves, test/kernel-rig.sh: uid 2000 with groups 1015 and 3003
//! reaches a setuid program as real 2000, effective and saved 0, those groups
//! (1), a setgid one with the file's group (2); neither bit or not root's,
//! refused (3, 4); only LANG, PATH and TERM reach it (5); its input, folder and
//! exit code are the caller's (1, 6); SIGINT goes on (7), and its end hangs the
//! program up (8); a caller whose real and effective numbers differ, or whose
//! pid is taken over, gains nothing (9, 10); each injected call failed ends the
//! start with nothing run (12); root starts it directly (13); sud gone, said
//! (14); a holder of the socket that is not root, sent nothing (14); stock
//! busybox su lets 2000 in as sys by sys's password and refuses a wrong one
//! (15, 16, 19).

pub fn main(args: Vec<String>) -> i32 {
    crate::standin::run("su", args)
}
