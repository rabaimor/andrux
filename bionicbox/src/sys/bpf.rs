//! One entry of a BPF map pinned in the kernel's bpf filesystem, written by
//! bpf(2), which bionic declares no function for.
use super::{c, cs};
use std::io;
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::os::raw::{c_int, c_long};

extern "C" {
    fn syscall(number: c_long, ...) -> c_long;
}
// the words zero writes, each eight bytes, where bpf_attr has them
const _: () = assert!(c::bpf_attr_pathname == 0 && c::bpf_attr_bpf_fd == 8, "OBJ_GET's words not as C has them");
const _: () = assert!(c::bpf_attr_map_fd == 0 && c::bpf_attr_key == 8 && c::bpf_attr_value == 16 && c::bpf_attr_flags == 24, "MAP_UPDATE_ELEM's words not as C has them");

/// The words are union bpf_attr's, an address 64 bits wide on every processor.
fn bpf<const N: usize>(cmd: c_int, words: [u64; N]) -> io::Result<c_int> {
    let r = unsafe { syscall(c::__NR_bpf, cmd, words.as_ptr(), std::mem::size_of_val(&words)) };
    if r < 0 { Err(io::Error::last_os_error()) } else { Ok(r as c_int) }
}
/// `key`'s entry in the map pinned at `path` made 0; no such file, not found,
/// asked of the folder first, since Linux before 4.4 has no word for a pinned
/// map and before 3.18 no bpf. The kernel reads as many bytes as an entry of
/// that map has, so eight serve any number.
pub fn zero(path: &str, key: u32) -> io::Result<()> {
    std::fs::metadata(path)?;
    let (p, nought) = (cs(path), 0u64);
    let map = unsafe { OwnedFd::from_raw_fd(bpf(c::BPF_OBJ_GET, [p.as_ptr() as usize as u64, 0])?) };
    bpf(c::BPF_MAP_UPDATE_ELEM, [map.as_raw_fd() as u64, &key as *const u32 as usize as u64, &nought as *const u64 as usize as u64, 0]).map(|_| ())
}
