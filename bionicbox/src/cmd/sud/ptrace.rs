//! What sud's start does to the program by ptrace, one part for each
//! processor: exec'd as full root and held at its exec stop, before the loader
//! or its first instruction, it runs setgroups(the caller's groups),
//! setresgid and setresuid itself, each through a system call instruction
//! written over the one at its pc, the instruction and the registers put back
//! after. aarch64 steps one instruction; armv7 and x86_64 stop at the call's
//! entry and exit, 32-bit ARM having no single step. At each stop the pc is
//! checked to be just past the injected instruction: a stop elsewhere is an
//! error, and start.rs kills the program. On 32-bit ARM a Thumb pc carries
//! bit 0.
use crate::sys::{self, c, pid_t};
use std::io;

fn err(s: &str) -> io::Error { io::Error::new(io::ErrorKind::Other, s.to_string()) }

/// The traced process's next stop, which must be by `want`. One that ended
/// before its exec did so with the errno of the step that failed.
pub fn stopped(pid: pid_t, want: i32) -> io::Result<()> {
    let (_, st) = sys::wait(pid, 0)?;
    // WIFSTOPPED: low byte 0x7f; WSTOPSIG: next byte
    if st & 0xff == 0 { return Err(io::Error::from_raw_os_error((st >> 8) & 0xff)); }
    if st & 0xff != 0x7f { return Err(err(&format!("no stop, status {st:#x}"))); }
    let sig = (st >> 8) & 0xff;
    if sig & 0x7f != want { return Err(err(&format!("a stop by signal {sig}, not {want}"))); }
    Ok(())
}
fn stopped_trap(pid: pid_t) -> io::Result<()> { stopped(pid, sys::SIGTRAP) }

/// From here the kernel kills the process when its tracer ends; then it goes
/// on, without the signal it stopped by.
pub fn guard(p: pid_t) -> io::Result<()> {
    sys::pt(c::PTRACE_SETOPTIONS, p, 0, c::PTRACE_O_EXITKILL)?;
    sys::pt(c::PTRACE_CONT, p, 0, 0).map(|_| ())
}
/// Traced no more, and so killed no more with this process.
pub fn let_go(p: pid_t) -> io::Result<()> { sys::pt(c::PTRACE_DETACH, p, 0, 0).map(|_| ()) }
pub fn kill(p: pid_t) {
    let _ = sys::pt(c::PTRACE_KILL, p, 0, 0);
    let _ = sys::send_signal(p, sys::SIGKILL);
}

// ---------------------------------------------------------------- aarch64
#[cfg(target_arch = "aarch64")]
mod arch {
    use super::*;
    #[repr(C)]
    #[derive(Clone, Copy)]
    pub struct R { pub regs: [u64; 31], pub sp: u64, pub pc: u64, pub pstate: u64 }
    sys::as_c!(R, size_user_pt_regs, regs user_pt_regs_regs, sp user_pt_regs_sp, pc user_pt_regs_pc, pstate user_pt_regs_pstate);
    pub use c::{__NR_setgroups as NR_GROUPS, __NR_setresgid as NR_RESGID, __NR_setresuid as NR_RESUID};
    pub fn get(p: pid_t) -> io::Result<R> {
        let mut r = R { regs: [0; 31], sp: 0, pc: 0, pstate: 0 };
        let mut v = sys::iovec { base: &mut r as *mut R as *mut _, len: std::mem::size_of::<R>() };
        sys::pt(c::PTRACE_GETREGSET, p, c::NT_PRSTATUS, &mut v as *mut _ as usize)?;
        Ok(r)
    }
    pub fn set(p: pid_t, r: &R) -> io::Result<()> {
        let mut new = *r;
        let mut v = sys::iovec { base: &mut new as *mut R as *mut _, len: std::mem::size_of::<R>() };
        sys::pt(c::PTRACE_SETREGSET, p, c::NT_PRSTATUS, &mut v as *mut _ as usize).map(|_| ())
    }
    pub fn pc(r: &R) -> u64 { r.pc }
    pub fn sp(r: &R) -> u64 { r.sp }
    pub fn iaddr(r: &R) -> u64 { r.pc }
    pub fn ilen(_r: &R) -> u64 { 4 }
    pub fn trap(_r: &R, w: u64) -> u64 { (w & !0xffff_ffff) | 0xd400_0001 }
    pub fn mode(_r: &R) -> &'static str { "aarch64" }
    /// one call: its registers set, one step, its result
    pub fn call(p: pid_t, saved: &R, nr: u64, a: [u64; 3]) -> io::Result<i64> {
        let mut r = *saved;
        r.regs[8] = nr;
        r.regs[0] = a[0]; r.regs[1] = a[1]; r.regs[2] = a[2];
        set(p, &r)?;
        sys::pt(c::PTRACE_SINGLESTEP, p, 0, 0)?;
        stopped_trap(p)?;
        let r = get(p)?;
        if r.pc != iaddr(saved) + ilen(saved) { return Err(err(&format!("a stop at {:#x}, not after the call at {:#x}", r.pc, iaddr(saved)))); }
        Ok(r.regs[0] as i64)
    }
}

// ---------------------------------------------------------------- armv7
#[cfg(target_arch = "arm")]
mod arch {
    use super::*;
    #[repr(C)]
    #[derive(Clone, Copy)]
    pub struct R { pub u: [u32; c::size_pt_regs / 4] }
    // r0 first, the call's words in it and the next two, its number in r7
    const _: () = assert!(c::pt_regs_ARM_r0 == 0);
    const R7: usize = c::pt_regs_ARM_r7 / 4;
    const SP: usize = c::pt_regs_ARM_sp / 4;
    const PC: usize = c::pt_regs_ARM_pc / 4;
    const CPSR: usize = c::pt_regs_ARM_cpsr / 4;
    pub use c::{__NR_setgroups32 as NR_GROUPS, __NR_setresgid32 as NR_RESGID, __NR_setresuid32 as NR_RESUID};
    pub fn get(p: pid_t) -> io::Result<R> {
        let mut r = R { u: [0; c::size_pt_regs / 4] };
        sys::pt(c::PTRACE_GETREGS, p, 0, &mut r as *mut R as usize)?;
        Ok(r)
    }
    pub fn set(p: pid_t, r: &R) -> io::Result<()> {
        let mut new = *r;
        sys::pt(c::PTRACE_SETREGS, p, 0, &mut new as *mut R as usize).map(|_| ())
    }
    fn thumb(r: &R) -> bool { r.u[CPSR] & c::PSR_T_BIT != 0 }
    pub fn pc(r: &R) -> u64 { r.u[PC] as u64 }
    pub fn sp(r: &R) -> u64 { r.u[SP] as u64 }
    /// a Thumb pc carries bit 0; the instruction is at the even address
    pub fn iaddr(r: &R) -> u64 { (r.u[PC] & !1) as u64 }
    pub fn ilen(r: &R) -> u64 { if thumb(r) { 2 } else { 4 } }
    pub fn trap(r: &R, w: u64) -> u64 { if thumb(r) { (w & !0xffff) | 0xdf00 } else { 0xef00_0000 } }
    pub fn mode(r: &R) -> &'static str { if thumb(r) { "thumb" } else { "arm" } }
    fn step(p: pid_t) -> io::Result<()> {
        sys::pt(c::PTRACE_SYSCALL, p, 0, 0)?;
        stopped_trap(p)
    }
    pub fn call(p: pid_t, saved: &R, nr: u64, a: [u64; 3]) -> io::Result<i64> {
        let mut r = *saved;
        r.u[R7] = nr as u32;
        r.u[0] = a[0] as u32; r.u[1] = a[1] as u32; r.u[2] = a[2] as u32;
        set(p, &r)?;
        step(p)?; // entry
        let e = get(p)?;
        if (e.u[PC] & !1) as u64 != iaddr(saved) + ilen(saved) { return Err(err(&format!("an entry stop at {:#x}, not after the call at {:#x}", e.u[PC], iaddr(saved)))); }
        step(p)?; // exit
        let x = get(p)?;
        Ok(x.u[0] as i32 as i64)
    }
}

// ---------------------------------------------------------------- x86_64
#[cfg(target_arch = "x86_64")]
mod arch {
    use super::*;
    #[repr(C)]
    #[derive(Clone, Copy)]
    pub struct R { pub r: [u64; c::size_user_regs_struct / 8] }
    const RAX: usize = c::user_regs_struct_rax / 8;
    const RDX: usize = c::user_regs_struct_rdx / 8;
    const RSI: usize = c::user_regs_struct_rsi / 8;
    const RDI: usize = c::user_regs_struct_rdi / 8;
    const ORIG: usize = c::user_regs_struct_orig_rax / 8;
    const RIP: usize = c::user_regs_struct_rip / 8;
    const RSP: usize = c::user_regs_struct_rsp / 8;
    pub use c::{__NR_setgroups as NR_GROUPS, __NR_setresgid as NR_RESGID, __NR_setresuid as NR_RESUID};
    pub fn get(p: pid_t) -> io::Result<R> {
        let mut r = R { r: [0; c::size_user_regs_struct / 8] };
        sys::pt(c::PTRACE_GETREGS, p, 0, &mut r as *mut R as usize)?;
        Ok(r)
    }
    pub fn set(p: pid_t, r: &R) -> io::Result<()> {
        let mut new = *r;
        sys::pt(c::PTRACE_SETREGS, p, 0, &mut new as *mut R as usize).map(|_| ())
    }
    pub fn pc(r: &R) -> u64 { r.r[RIP] }
    pub fn sp(r: &R) -> u64 { r.r[RSP] }
    pub fn iaddr(r: &R) -> u64 { r.r[RIP] }
    pub fn ilen(_r: &R) -> u64 { 2 }
    pub fn trap(_r: &R, w: u64) -> u64 { (w & !0xffff) | 0x050f }
    pub fn mode(_r: &R) -> &'static str { "x86_64" }
    fn step(p: pid_t) -> io::Result<()> {
        sys::pt(c::PTRACE_SYSCALL, p, 0, 0)?;
        stopped_trap(p)
    }
    pub fn call(p: pid_t, saved: &R, nr: u64, a: [u64; 3]) -> io::Result<i64> {
        let mut r = *saved;
        r.r[RAX] = nr; r.r[ORIG] = u64::MAX;
        r.r[RDI] = a[0]; r.r[RSI] = a[1]; r.r[RDX] = a[2];
        set(p, &r)?;
        step(p)?; // entry
        let e = get(p)?;
        if e.r[RIP] != iaddr(saved) + ilen(saved) { return Err(err(&format!("an entry stop at {:#x}, not after the call at {:#x}", e.r[RIP], iaddr(saved)))); }
        step(p)?; // exit
        let x = get(p)?;
        Ok(x.r[RAX] as i64)
    }
}

/// The call's number; the kernel rig's build, the feature kfault, swaps the
/// k-th for one no kernel has, by a file run/sud/fault-k, so the real call
/// fails there, and holds before it by run/sud/hold-k. No release carries it.
fn nr(_k: u32, n: u64) -> u64 {
    super::start::hold(&_k.to_string());
    #[cfg(feature = "kfault")]
    if std::path::Path::new(&crate::os::run(&format!("sud/fault-{_k}"))).exists() { return 0xffff; }
    n
}

pub struct Ids { pub ruid: u32, pub euid: u32, pub rgid: u32, pub egid: u32, pub groups: Vec<u32> }

fn peek(p: pid_t, a: u64) -> io::Result<u64> { sys::pt(c::PTRACE_PEEKTEXT, p, a as usize, 0).map(|w| w as usize as u64) }
fn poke(p: pid_t, req: i32, a: u64, w: u64) -> io::Result<()> { sys::pt(req, p, a as usize, w as usize).map(|_| ()) }

/// The three calls inside a process held at its exec stop, still held after.
/// An error unless each returned 0. The line it says, for sud's log.
pub fn set_ids(p: pid_t, ids: &Ids) -> io::Result<String> {
    let saved = arch::get(p)?;
    let at = arch::iaddr(&saved);
    let word = peek(p, at)?;
    poke(p, c::PTRACE_POKETEXT, at, arch::trap(&saved, word))?;
    // the group list, written below the stack pointer, the words there
    // saved and put back
    let ws = std::mem::size_of::<usize>() as u64;
    let n = ids.groups.len() as u64;
    let bytes = (n * 4 + ws - 1) / ws * ws;
    let gp = (arch::sp(&saved).wrapping_sub(256 + bytes)) & !15;
    let mut old = vec![];
    let mut i = 0;
    while i < bytes {
        old.push(peek(p, gp + i)?);
        i += ws;
    }
    let mut buf = vec![0u8; bytes as usize];
    for (k, g) in ids.groups.iter().enumerate() { buf[k * 4..k * 4 + 4].copy_from_slice(&g.to_ne_bytes()); }
    for (k, ch) in buf.chunks(ws as usize).enumerate() {
        let w = if ws == 8 { u64::from_ne_bytes(ch.try_into().unwrap()) } else { u32::from_ne_bytes(ch.try_into().unwrap()) as u64 };
        poke(p, c::PTRACE_POKEDATA, gp + k as u64 * ws, w)?;
    }
    let r1 = arch::call(p, &saved, nr(1, arch::NR_GROUPS), [n, gp, 0])?;
    for (k, w) in old.iter().enumerate() { poke(p, c::PTRACE_POKEDATA, gp + k as u64 * ws, *w)?; }
    let r2 = arch::call(p, &saved, nr(2, arch::NR_RESGID), [ids.rgid as u64, ids.egid as u64, ids.egid as u64])?;
    let r3 = arch::call(p, &saved, nr(3, arch::NR_RESUID), [ids.ruid as u64, ids.euid as u64, ids.euid as u64])?;
    poke(p, c::PTRACE_POKETEXT, at, word)?;
    arch::set(p, &saved)?;
    let line = format!("{}, at pc {:#x}: setgroups {r1}, setresgid {r2}, setresuid {r3}", arch::mode(&saved), arch::pc(&saved));
    if r1 != 0 || r2 != 0 || r3 != 0 { return Err(err(&line)); }
    Ok(line)
}

/// For the child, before its exec: be traced by the parent.
pub fn traceme() -> io::Result<()> { sys::pt(c::PTRACE_TRACEME, 0, 0, 0).map(|_| ()) }
