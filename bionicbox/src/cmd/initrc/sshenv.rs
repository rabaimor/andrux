//! Android's environment for sshd's logins, rewritten at every start: one
//! SetEnv line of every NAME=VALUE that holds for every user alike, in
//! run/sshd/android-environ.conf.
use super::say;
use crate::environ;
use crate::os;

pub(super) fn write(me: &str) {
    // Android's environment for sshd's logins, rewritten at every start: one
    // SetEnv line of every NAME=VALUE that holds for every user alike.
    let all = environ::build(None);
    let mut line = format!("SetEnv PATH=\"{}\"", all.path);
    for w in &all.words {
        let Some((n, v)) = w.split_once('=') else { continue };
        if n == "PATH" { continue; }
        if v.contains('"') || v.contains('\n') {
            eprintln!("[!] initrc: {n} holds a quote or a line break: left out of sshd's environment");
            continue;
        }
        line.push_str(&format!(" {n}=\"{v}\""));
    }
    let s = os::run("sshd");
    let newf = format!("{s}/.android-environ.conf.new");
    let body = format!("# Written by {me} at every start, from Android's own environment:\n# every ssh login's variables, as the door's sessions have them.\n{line}\n");
    let ok = os::mkdir_all(&s).is_ok() && os::chmod(&s, "755").is_ok() && std::fs::write(&newf, body).is_ok() && os::chmod(&newf, "644").is_ok() && os::rename(&newf, &format!("{s}/android-environ.conf")).is_ok();
    if ok {
        say(&format!("[+] sshd's environment for its logins: {s}/android-environ.conf"));
    } else {
        say(&format!("[!] sshd's environment for its logins could not be written to {s}/android-environ.conf"));
    }

}
