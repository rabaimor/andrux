//! Paths and acts. The release build makes each act by the kernel's own call;
//! the rigs' build, the feature rig, puts Android's paths and the root under
//! BIONICBOX_RIG and makes each act as the rig's stand-ins did: the same line
//! into the rig's log, the same fault files read.

use crate::sys;
use std::io;

// The system's folders, from its layout file, compiled in by build.sh as
// every recipe reads them: nothing finds a path at run time.
pub const ROOT: &str = env!("BBX_ROOT");
pub const BINDIR: &str = env!("BBX_BINDIR");
pub const LIBDIR: &str = env!("BBX_LIBDIR");
pub const SYSCONFDIR: &str = env!("BBX_SYSCONFDIR");
pub const LOCALSTATEDIR: &str = env!("BBX_LOCALSTATEDIR");
pub const RUNSTATEDIR: &str = env!("BBX_RUNSTATEDIR");
pub const TEMPDIR: &str = env!("BBX_TEMPDIR");
pub const LOCALDIR: &str = env!("BBX_LOCALDIR");

#[cfg(feature = "rig")]
fn rig() -> &'static str {
    use std::sync::OnceLock;
    static R: OnceLock<String> = OnceLock::new();
    R.get_or_init(|| match std::env::var("BIONICBOX_RIG") {
        Ok(v) if v.starts_with('/') => v,
        _ => {
            eprintln!("bionicbox: the rig's build needs BIONICBOX_RIG, the rig's folder");
            std::process::exit(2)
        }
    })
}

/// The system's root: the layout's, or the rig's copy of the tree.
pub fn root() -> String {
    #[cfg(feature = "rig")]
    {
        return format!("{}/root", rig());
    }
    #[cfg(not(feature = "rig"))]
    ROOT.to_string()
}
pub fn rootp(rel: &str) -> String { format!("{}/{}", root(), rel) }
pub fn bin(name: &str) -> String { format!("{}/{}/{}", root(), BINDIR, name) }
pub fn etc(name: &str) -> String { format!("{}/{}/{}", root(), SYSCONFDIR, name) }
pub fn lib(rel: &str) -> String { format!("{}/{}/{}", root(), LIBDIR, rel) }
pub fn run(rel: &str) -> String { if rel.is_empty() { format!("{}/{}", root(), RUNSTATEDIR) } else { format!("{}/{}/{}", root(), RUNSTATEDIR, rel) } }
pub fn tmp() -> String { format!("{}/{}", root(), TEMPDIR) }
pub fn var(rel: &str) -> String { format!("{}/{}/{}", root(), LOCALSTATEDIR, rel) }
pub fn local_bin() -> String { format!("{}/{}/bin", root(), LOCALDIR) }

/// A path of Android's own, /proc, /system, /dev: the rig's copy in its build.
pub fn sysp(p: &str) -> String {
    // the rig's stand-ins for Android's programs are in its bin, as the shell
    // door's rig turned /system/bin into it
    #[cfg(feature = "rig")]
    {
        if let Some(rest) = p.strip_prefix("/system/bin") {
            return format!("{}/bin{}", rig(), rest);
        }
        return format!("{}{}", rig(), p);
    }
    #[cfg(not(feature = "rig"))]
    p.to_string()
}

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
fn fault(name: &str) -> bool { std::path::Path::new(&format!("{}/{}", rig(), name)).exists() }
#[cfg(feature = "rig")]
fn failed() -> io::Error { io::Error::new(io::ErrorKind::Other, "the rig's stand-in failed") }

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

/// The view of the mounts a process stands in, by name: mnt:[digits].
pub fn view_of(pid: &str) -> Option<String> {
    std::fs::read_link(sysp(&format!("/proc/{pid}/ns/mnt"))).ok().map(|p| p.to_string_lossy().into_owned())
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

/// Android's own number of a name, bionic's table and its rules for apps.
pub fn android_uid(name: &str) -> Option<u32> {
    #[cfg(feature = "rig")]
    {
        let o = std::process::Command::new(format!("{}/bin/id", rig())).args(["-u", name]).env_clear().output().ok()?;
        if !o.status.success() { return None; }
        return String::from_utf8_lossy(&o.stdout).trim().parse().ok();
    }
    #[cfg(not(feature = "rig"))]
    sys::ids_of_name(name).map(|(u, _)| u)
}
/// Android's own name of a number.
pub fn android_name(u: u32) -> Option<String> {
    #[cfg(feature = "rig")]
    {
        let o = std::process::Command::new(format!("{}/bin/id", rig())).args(["-nu", &u.to_string()]).env_clear().output().ok()?;
        if !o.status.success() { return None; }
        return Some(String::from_utf8_lossy(&o.stdout).trim().to_string());
    }
    #[cfg(not(feature = "rig"))]
    sys::name_of_uid(u)
}

/// The numbers of a process, by its status file: Uid's four, Gid's four, Groups.
pub struct Ids { pub uid: Vec<String>, pub gid: Vec<String>, pub groups: Vec<String> }
pub fn ids_of(status: &str) -> Option<Ids> {
    let t = std::fs::read_to_string(status).ok()?;
    let mut ids = Ids { uid: vec![], gid: vec![], groups: vec![] };
    for l in t.lines() {
        let mut w = l.split_whitespace();
        match w.next() {
            Some("Uid:") => ids.uid = w.map(String::from).collect(),
            Some("Gid:") => ids.gid = w.map(String::from).collect(),
            Some("Groups:") => ids.groups = w.map(String::from).collect(),
            _ => {}
        }
    }
    Some(ids)
}
/// The real number of this process, as its status file shows it.
pub fn me() -> Option<u32> {
    ids_of(&sysp("/proc/self/status"))?.uid.first()?.parse().ok()
}
