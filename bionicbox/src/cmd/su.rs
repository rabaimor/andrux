//! su: the stand-in for the stock su of the package that ships
//! usr/lib/sud/su, busybox's by default: becoming another user by its password.
//!
//! Contract: run by root, it starts usr/lib/sud/su itself, as a setuid file
//! run by root changes nothing, the caller's environment kept. Run by anyone
//! else, it asks sud, at the abstract socket @<root>/run/sud/socket and only
//! when that socket's holder is root, to start usr/lib/sud/su as the kernel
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
//! (15, 16, 19); on a terminal, each case the same to the byte as the kernel's
//! own setuid start of the same program: its size, keys, stops, pipes, a
//! megabyte each way, its end and the terminal's (29 to 50), and stock su's
//! shell with its jobs (55).

pub fn main(args: Vec<std::ffi::OsString>) -> i32 {
    crate::standin::run("su", args)
}
