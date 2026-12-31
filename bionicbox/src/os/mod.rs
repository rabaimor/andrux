//! Paths and acts. The release build makes each act by the kernel's own call;
//! the rigs' build, the feature rig, puts Android's paths and the root under
//! BIONICBOX_RIG and makes each act as the rig's stand-ins did: the same line
//! into the rig's log, the same fault files read.
//!
//! This part: the system's folders, compiled in from its layout file, and
//! Android's own paths; act.rs the acts, ids.rs the numbers read back,
//! init.rs what Android's init is asked, network.rs the kernel's network,
//! cgroup.rs the way out of Android's process group, memory.rs the limit on
//! the system's memory, selfmount.rs the tree in a mount of its own.
mod act;
mod cgroup;
mod ids;
mod init;
mod memory;
mod network;
mod selfmount;
pub use act::*;
use cgroup::mount_of;
pub use cgroup::{in_process_group, leads_process_group, leave_process_group, process_groups, thaw};
pub use ids::*;
pub use init::*;
pub use memory::limit_memory;
pub use network::*;
pub use selfmount::*;

// The system's folders, from its layout file, compiled in by build.sh as
// every recipe reads them: nothing finds a path at run time.
pub const ROOT: &str = env!("BBX_ROOT");
pub const BINDIR: &str = env!("BBX_BINDIR");
pub const SBINDIR: &str = env!("BBX_SBINDIR");
pub const LIBDIR: &str = env!("BBX_LIBDIR");
pub const SYSCONFDIR: &str = env!("BBX_SYSCONFDIR");
pub const LOCALSTATEDIR: &str = env!("BBX_LOCALSTATEDIR");
pub const RUNSTATEDIR: &str = env!("BBX_RUNSTATEDIR");
pub const TEMPDIR: &str = env!("BBX_TEMPDIR");
pub const LOCALDIR: &str = env!("BBX_LOCALDIR");

#[cfg(feature = "rig")]
pub(crate) fn rig() -> &'static str {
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
pub fn bin(name: &str) -> String { format!("{}/{}/{}", root(), BINDIR, name) }
/// Where the tools root runs lie, setfiles and nologin among them: beside the
/// others in the default layout, in a folder of their own in one that has it.
pub fn sbin(name: &str) -> String { format!("{}/{}/{}", root(), SBINDIR, name) }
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

