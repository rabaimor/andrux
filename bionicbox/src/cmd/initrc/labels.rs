//! The tree's labels, put back once Android has taken them. After a system
//! update that changes its rules for /data, Android's init labels every file
//! there by those, the tree's among them, and from then on only root may run
//! its programs. It does so before any early hook, so the look is here, before
//! dinit starts: one program's label, held to file_contexts by setfiles
//! itself, and once it is another, setfiles over the whole tree.
//!
//! .autorelabel at the tree's root asks for the same, as on a Linux with
//! SELinux: root makes it by hand after a change to file_contexts, initrc
//! before a run of its own, and it goes once a run ended well, so that one
//! cut off, whose first labels are right already, is made again.
use super::say;
use crate::os;
use std::process::{Command, Stdio};

/// setfiles with these words: what it wrote, or its first complaint.
fn setfiles(words: &[&str]) -> Result<String, String> {
    let p = os::sbin("setfiles");
    match Command::new(&p).args(words).env_clear().stdin(Stdio::null()).output() {
        Ok(o) if o.status.success() => Ok(String::from_utf8_lossy(&o.stdout).into_owned()),
        Ok(o) => Err(String::from_utf8_lossy(&o.stderr).lines().next().map_or_else(|| format!("{p} failed"), String::from)),
        Err(e) => Err(format!("{p}: {e}")),
    }
}

pub(super) fn labels() {
    let (root, spec) = (os::root(), os::etc("selinux/targeted/contexts/files/file_contexts"));
    let asks = format!("{root}/.autorelabel");
    let mut why = "as .autorelabel asks";
    if !std::path::Path::new(&asks).exists() {
        match setfiles(&["-q", "-n", "-o", "-", &spec, &os::bin("busybox")]) {
            Ok(wrong) if wrong.is_empty() => return,
            Ok(_) => why = "which Android has changed, as after a system update",
            Err(e) => return say(&format!("[!] the tree's labels could not be looked at, and stay as they are: {e}")),
        }
        let _ = std::fs::write(&asks, "");
    }
    say(&format!("[*] the tree's SELinux labels, {why}:"));
    say(&format!("    {} -q {spec} {root}", os::sbin("setfiles")));
    match setfiles(&["-q", &spec, &root]) {
        Ok(_) => { let _ = std::fs::remove_file(&asks); }
        Err(e) => say(&format!("[!] not every label could be set; {asks} stays, so the next start sets them again: {e}")),
    }
}
