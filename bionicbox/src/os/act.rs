//! The acts: each the kernel's own call in a release, the rig's log line and
//! fault file in the rigs' build.
#[cfg(feature = "rig")]
use super::rig;
#[allow(unused_imports)]
use crate::sys;
use std::io;

#[cfg(feature = "rig")]
pub fn log(line: &str) {
    use std::io::Write;
    if let Ok(mut f) = std::fs::OpenOptions::new().append(true).create(true).open(format!("{}/log", rig())) {
        let _ = writeln!(f, "{line}");
    }
}
/// A fault the rig asks for by a file of its folder; never in a release.
pub fn rig_fault(_name: &str) -> bool {
    #[cfg(feature = "rig")]
    return fault(_name);
    #[cfg(not(feature = "rig"))]
    false
}
#[cfg(feature = "rig")]
pub(crate) fn fault(name: &str) -> bool { std::path::Path::new(&format!("{}/{}", rig(), name)).exists() }
#[cfg(feature = "rig")]
pub(super) fn failed() -> io::Error { io::Error::new(io::ErrorKind::Other, "the rig's stand-in failed") }

pub fn mkdir(p: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    log(&format!("mkdir {p}"));
    std::fs::create_dir(p)
}
pub fn mkdir_all(p: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    log(&format!("mkdir -p {p}"));
    std::fs::create_dir_all(p)
}
pub fn mkdir_mode(p: &str, mode: u32) -> io::Result<()> {
    use std::os::unix::fs::DirBuilderExt;
    #[cfg(feature = "rig")]
    log(&format!("mkdir -m {:o} {p}", mode));
    std::fs::DirBuilder::new().mode(mode).create(p)?;
    // the umask takes no part, as mkdir -m
    chmod_quiet(p, mode)
}
fn chmod_quiet(p: &str, mode: u32) -> io::Result<()> {
    use std::os::unix::fs::PermissionsExt;
    std::fs::set_permissions(p, std::fs::Permissions::from_mode(mode))
}
/// mode as the table or a line writes it, octal digits
pub fn chmod(p: &str, mode: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    log(&format!("chmod {mode} {p}"));
    let m = u32::from_str_radix(mode, 8).map_err(|_| io::Error::new(io::ErrorKind::InvalidInput, "no mode"))?;
    chmod_quiet(p, m)
}
pub fn chown(p: &str, u: u32, g: u32) -> io::Result<()> {
    #[cfg(feature = "rig")]
    {
        log(&format!("chown {u}:{g} {p}"));
        if fault("mutant-chown-fails") { return Err(failed()); }
        return Ok(());
    }
    #[cfg(not(feature = "rig"))]
    std::os::unix::fs::chown(p, Some(u), Some(g))
}
pub fn rmdir(p: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    log(&format!("rmdir {p}"));
    std::fs::remove_dir(p)
}
pub fn copy(a: &str, b: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    log(&format!("cp {a} {b}"));
    std::fs::copy(a, b).map(|_| ())
}
pub fn symlink(target: &str, p: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    log(&format!("ln -s {target} {p}"));
    std::os::unix::fs::symlink(target, p)
}
pub fn rename(a: &str, b: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    log(&format!("mv -f {a} {b}"));
    std::fs::rename(a, b)
}
/// Words into a file of the kernel's, one that is there already: with the
/// flag that makes a file, a missing one would read as "permission denied".
pub fn put(p: &str, words: &str) -> io::Result<()> {
    use std::io::Write;
    #[cfg(feature = "rig")]
    {
        log(&format!("echo {words} > {p}"));
        if fault(&format!("fail-{}", p.rsplit('/').next().unwrap_or(""))) { return Err(failed()); }
    }
    std::fs::OpenOptions::new().write(true).create(cfg!(feature = "rig")).truncate(true).open(p)?.write_all(words.as_bytes())
}
pub fn mount_tmpfs(tgt: &str, opts: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    {
        log(&format!("mount -t tmpfs -o {opts} tmpfs {tgt}"));
        if fault("fail-mount") { return Err(failed()); }
        use std::io::Write;
        if let Ok(mut f) = std::fs::OpenOptions::new().append(true).create(true).open(format!("{}/mounts", rig())) {
            let _ = writeln!(f, "-t tmpfs -o {opts} tmpfs {tgt}");
        }
        return Ok(());
    }
    #[cfg(not(feature = "rig"))]
    sys::mount_tmpfs(tgt, opts)
}
pub fn umount(tgt: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    {
        log(&format!("umount {tgt}"));
        return Ok(());
    }
    #[cfg(not(feature = "rig"))]
    sys::unmount(tgt)
}
/// Off at once for whoever comes next, and in full once its last user is gone.
pub fn detach(tgt: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    {
        log(&format!("umount -l {tgt}"));
        return Ok(());
    }
    #[cfg(not(feature = "rig"))]
    sys::detach(tgt)
}
pub fn set_label(p: &str, l: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    {
        log(&format!("setfattr -n security.selinux -v {l} {p}"));
        if fault("fail-setfattr") { return Err(failed()); }
        return Ok(());
    }
    #[cfg(not(feature = "rig"))]
    sys::set_label(p, l)
}

/// Into init's own view of the mounts.
pub fn enter_init_view() -> io::Result<()> {
    #[cfg(feature = "rig")]
    {
        let r = rig();
        log(&format!("nsenter --mount={r}/proc/1/ns/mnt --"));
        if !fault("mutant-nsenter") {
            let v = std::fs::read_link(format!("{r}/proc/1/ns/mnt"))?;
            let _ = std::fs::remove_file(format!("{r}/proc/self/ns/mnt"));
            std::os::unix::fs::symlink(&v, format!("{r}/proc/self/ns/mnt"))?;
            std::fs::copy(format!("{r}/views/init.mountinfo"), format!("{r}/proc/self/mountinfo"))?;
        }
        return Ok(());
    }
    #[cfg(not(feature = "rig"))]
    {
        use std::os::fd::AsRawFd;
        let f = std::fs::File::open("/proc/1/ns/mnt")?;
        sys::setns_mnt(f.as_raw_fd())
    }
}

/// The drop: the whole group list, then the group, then the number.
pub fn drop_to(u: u32, g: u32, groups: &[u32]) -> io::Result<()> {
    #[cfg(feature = "rig")]
    {
        let mut spec = format!(":{u}");
        for x in groups { spec.push_str(&format!(":{x}")); }
        log(&format!("drop {spec}"));
        // the drop as the kernel shows it, in the status file read back
        let (mut u, mut g) = (u, g);
        let mut gs: Vec<String> = groups.iter().map(|x| x.to_string()).collect();
        if fault("mutant-chpst-keeps-root") { u = 0; g = 0; gs = vec!["0".into()]; }
        if fault("mutant-chpst-adds-group") { gs.push("1007".into()); }
        let st = format!("Name:\tsh\nUid:\t{u}\t{u}\t{u}\t{u}\nGid:\t{g}\t{g}\t{g}\t{g}\nGroups:\t{} \n", gs.join(" "));
        return std::fs::write(format!("{}/proc/self/status", rig()), st);
    }
    #[cfg(not(feature = "rig"))]
    {
        sys::set_groups(groups)?;
        sys::set_resgid(g, g, g)?;
        sys::set_resuid(u, u, u)
    }
}

