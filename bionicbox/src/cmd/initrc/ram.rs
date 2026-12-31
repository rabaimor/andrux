//! initrc's boot work, each a step of its own: the root in a mount of its own,
//! where the kernel starts setuid programs; run, and tmp when etc/fstab
//! names it a tmpfs, made RAM folders with the table's owner, mode and label;
//! run/user and each user's folder in it; /dev/shm; etc/machine-id once.
use super::{ctx, die, mounted, say};
use crate::os;
use crate::table;

/// The root mounted onto itself without Android's nosuid, os/selfmount.rs,
/// before anything is mounted in it: at a new boot alone. A refusal is said
/// and the start goes on, su and the others then by sud alone.
pub(super) fn own_mount() {
    let r = os::root();
    if mounted(&r) {
        say(&format!("[+] {r} is a mount of its own already: left as it is"));
    } else if let Some(p) = os::mounted_inside(&r) {
        // a mount of the root over it would hide it from every new program
        say(&format!("[!] {p} is mounted already: {r} becomes a mount of its own at the phone's next start"));
    } else {
        match os::self_mount(&r) {
            Ok(()) => say(&format!("[+] {r}: a mount of its own, setuid programs honoured in it")),
            Err(e) => say(&format!("[!] {r} could not be made a mount of its own: {e}, in SELinux context {}; the kernel starts no setuid program from it", ctx())),
        }
    }
}

/// run, and tmp by fstab's word, as RAM folders; whether this was a new
/// boot, run mounted here.
pub(super) fn ram_folders(lay: &str) -> bool {
    // tmp's line of etc/fstab, when one names it a tmpfs: its options.
    let tmpp = os::tmp();
    let mut ft = String::new();
    if let Ok(t) = std::fs::read_to_string(os::etc("fstab")) {
        for l in t.lines() {
            let w: Vec<&str> = l.split_whitespace().collect();
            if w.is_empty() || w[0].starts_with('#') { continue; }
            if w.get(1) == Some(&tmpp.as_str()) && w.get(2) == Some(&"tmpfs") {
                ft = w.get(3).unwrap_or(&"defaults").to_string();
            }
        }
    }
    let mut ram = vec![("run", os::run(""))];
    if !ft.is_empty() {
        if !ft.chars().all(|c| c.is_ascii_alphanumeric() || "=,._%-".contains(c)) {
            die(&format!("etc/fstab's options for {tmpp}, '{ft}', hold a character a line would take apart: nothing mounted; nothing ran"));
        }
        ram.push(("tmp", tmpp.clone()));
    }
    let mut newboot = false;
    for (p, path) in &ram {
        if mounted(path) {
            say(&format!("[+] {path} is a RAM folder already: left as it is"));
            continue;
        }
        // the table has each folder by its place under the root, as the layout names it
        let at = path.strip_prefix(&format!("{}/", os::root())).unwrap_or(path);
        let row = table::row(lay, at).filter(|x| {
            !x.owner.is_empty() && x.owner.chars().all(|c| c.is_ascii_digit())
                && !x.group.is_empty() && x.group.chars().all(|c| c.is_ascii_digit())
                && !x.mode.is_empty() && x.mode.chars().all(|c| ('0'..='7').contains(&c))
                && x.label.contains(':')
        });
        let Some(row) = row else { die(&format!("the table, {lay}, gives {at} no owner, mode or label: nothing mounted; nothing ran")) };
        let pp = std::path::Path::new(path);
        if !pp.is_dir() || pp.symlink_metadata().map(|m| m.file_type().is_symlink()).unwrap_or(true) {
            die(&format!("{path} is not a folder: nothing mounted; nothing ran"));
        }
        let mut o = format!("mode={},nosuid,nodev", row.mode);
        if *p == "tmp" && ft != "defaults" { o = format!("{o},{ft}"); }
        say(&format!("[*] {path}, a RAM folder, as Linux's /{p}:"));
        say(&format!("    mount -t tmpfs -o {o} tmpfs {path}"));
        if let Err(e) = os::mount_tmpfs(path, &o) {
            die(&format!("{path} could not be mounted as a RAM folder: {e}, in SELinux context {}; nothing ran", ctx()));
        }
        // its owner and label from the table, as every folder of the tree gets them
        let (u, g) = (row.owner.parse().unwrap_or(0), row.group.parse().unwrap_or(0));
        if os::chown(path, u, g).is_err() || os::set_label(path, &row.label).is_err() {
            let _ = os::umount(path);
            die(&format!("{path} could not be given its owner or its label, and was unmounted again; nothing ran"));
        }
        if *p == "run" { newboot = true; }
    }
    if ram.len() == 1 {
        say(&format!("[+] {tmpp} stays on storage, as Alpine's /tmp: a line of etc/fstab naming it a tmpfs puts it in RAM"));
    }

    newboot
}

/// run/user, 0755, and each user's own folder of etc/passwd's in it, 0700.
pub(super) fn run_user(newboot: bool) {
    // run/user, 0755, and each user's own folder of etc/passwd's in it, 0700.
    let ru = os::run("user");
    if newboot || !std::path::Path::new(&ru).is_dir() {
        if os::mkdir_all(&ru).is_ok() && os::chmod(&ru, "0755").is_ok() {
            if let Ok(t) = std::fs::read_to_string(os::etc("passwd")) {
                for l in t.lines() {
                    let f: Vec<&str> = l.splitn(5, ':').collect();
                    let (Some(pn), Some(pu), Some(pg)) = (f.first(), f.get(2), f.get(3)) else { continue };
                    if pu.is_empty() || !pu.chars().all(|c| c.is_ascii_digit()) || pg.is_empty() || !pg.chars().all(|c| c.is_ascii_digit()) { continue; }
                    let d = format!("{ru}/{pu}");
                    if std::path::Path::new(&d).is_dir() { continue; }
                    let ok = os::mkdir(&d).is_ok() && os::chown(&d, pu.parse().unwrap_or(0), pg.parse().unwrap_or(0)).is_ok() && os::chmod(&d, "0700").is_ok();
                    if !ok { say(&format!("[!] {d} could not be made {pn}'s")); }
                }
            }
            say(&format!("[+] {ru}: each user's XDG_RUNTIME_DIR"));
        } else {
            say(&format!("[!] {ru} could not be made: XDG_RUNTIME_DIR names folders that are not there"));
        }
    }

}

/// /dev/shm: a RAM folder, 1777, in init's view, made when it is not there.
pub(super) fn dev_shm() {
    // /dev/shm: a RAM folder, 1777, in init's view, made when it is not there.
    let shm = os::sysp("/dev/shm");
    let sp = std::path::Path::new(&shm);
    if mounted(&shm) {
        say("[+] /dev/shm is a RAM folder already: left as it is");
    } else if sp.symlink_metadata().map(|m| m.file_type().is_symlink() || !m.is_dir()).unwrap_or(false) {
        say("[!] /dev/shm is there and is no folder: left as it is");
    } else if os::mkdir_all(&shm).is_ok() && os::mount_tmpfs(&shm, "mode=1777,nosuid,nodev").is_ok() {
        say("[+] /dev/shm: a RAM folder, mode 1777");
    } else {
        say(&format!("[!] /dev/shm could not be made a RAM folder, in SELinux context {}", ctx()));
    }

}

/// etc/machine-id, once: 32 hex digits from the kernel's random id, 0444.
pub(super) fn machine_id() {
    // etc/machine-id, once: 32 hex digits from the kernel's random id, 0444.
    let mi = os::etc("machine-id");
    let cur = std::fs::read_to_string(&mi).ok().and_then(|t| t.lines().next().map(String::from)).unwrap_or_default();
    let hex = |s: &str| s.len() == 32 && s.chars().all(|c| c.is_ascii_digit() || ('a'..='f').contains(&c));
    if !hex(&cur) {
        let id: String = std::fs::read_to_string(os::sysp("/proc/sys/kernel/random/uuid")).unwrap_or_default().trim().chars().filter(|c| *c != '-').collect();
        let tmpf = format!("{mi}.new");
        let ok = hex(&id) && std::fs::write(&tmpf, format!("{id}\n")).is_ok() && os::chmod(&tmpf, "444").is_ok() && os::rename(&tmpf, &mi).is_ok();
        if ok {
            say(&format!("[+] {mi}: this system's id, {id}, written once"));
        } else {
            let _ = std::fs::remove_file(&tmpf);
            say(&format!("[!] {mi} could not be written"));
        }
    }

}
