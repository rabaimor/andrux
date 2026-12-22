//! One entry of a BPF map pinned in the kernel's bpf filesystem, written by
//! bpf(2), which bionic declares no function for.
use super::cs;
use std::io;
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::os::raw::{c_int, c_long};

extern "C" {
    fn syscall(number: c_long, ...) -> c_long;
}
#[cfg(target_arch = "aarch64")]
const NR_BPF: c_long = 280;
#[cfg(target_arch = "arm")]
const NR_BPF: c_long = 386;
#[cfg(target_arch = "x86_64")]
const NR_BPF: c_long = 321;
const MAP_UPDATE_ELEM: c_int = 2;
const OBJ_GET: c_int = 7;

/// The words are union bpf_attr's, an address 64 bits wide on every processor.
fn bpf<const N: usize>(cmd: c_int, words: [u64; N]) -> io::Result<c_int> {
    let r = unsafe { syscall(NR_BPF, cmd, words.as_ptr(), std::mem::size_of_val(&words)) };
    if r < 0 { Err(io::Error::last_os_error()) } else { Ok(r as c_int) }
}
/// `key`'s entry in the map pinned at `path` made 0. The kernel reads as many
/// bytes as an entry of that map has, so eight serve any number.
pub fn zero(path: &str, key: u32) -> io::Result<()> {
    let (p, nought) = (cs(path), 0u64);
    let map = unsafe { OwnedFd::from_raw_fd(bpf(OBJ_GET, [p.as_ptr() as usize as u64, 0])?) };
    bpf(MAP_UPDATE_ELEM, [map.as_raw_fd() as u64, &key as *const u32 as usize as u64, &nought as *const u64 as usize as u64, 0]).map(|_| ())
}
