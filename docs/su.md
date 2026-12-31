# su

How a user becomes another on andrux, and why it takes a service; started 2026-11-26, its way built on 2026-12-06, through sshd from 2026-12-13; rewritten 2026-12-16 for sud, setuid as a service, decided that night.

## 1. Why a setuid file can't serve

- On Linux, `su`, `passwd` and `doas` are setuid files: the kernel starts them with the caller's real uid and effective uid 0, and each program applies its own policy, the target's password for `su`, `doas.conf` for `doas`.
- `/data` is mounted `nosuid`, so no setuid file works from andrux's tree by itself. Since 2026-12-31 `initrc` mounts the root onto itself at each boot, that one mount without `nosuid`, and there the kernel starts setuid programs for whoever is inside; sud still starts them for everyone.
- Where one would, Samsung's DEFEX kills an app or adb's shell that a setuid file makes root (measured on the a53, a Galaxy A53 on Android 14).
- Root solutions grant `su` by uid, and KernelSU keeps only uids that belong to an installed app: a user of andrux's own can't stay on its list (read in its source at 3.2.5).
- A privilege change is always the kernel's act, and user space asks for one in four ways: a setuid file, a process already holding `CAP_SETUID`, a root process starting another, or kernel code. Apps have an empty capability ceiling on every Android, so only the third serves every caller: a root service.

## 2. sud, setuid as a service

- `sud` is a small root service under dinit. It starts the stock setuid programs as the kernel would start a setuid file: real uid the caller, effective and saved uid 0, the caller's groups. None of their logic is ours, and nothing goes through ssh.
- The programs are each preset's own: busybox's `su`, `passwd` and `login` in the minimal one; util-linux `su`, OpenDoas and shadow's `passwd`, `chsh`, `chfn`, `gpasswd` and `newgrp` in the recommended one. Each keeps its own policy: `su` the target's password, `doas` its `doas.conf`. sud holds no who-may-become-whom file of its own.
- Small stand-ins in `usr/bin`, part of bionicbox, ask it; the client's way to sud, and the list of programs sud starts as setuid, are open: [direction](direction.md), section 2.
- Root needs none of it: root's way in is the door, `usr/bin/enter`, which enters any user.

## 3. The start, by ptrace

- sud execs the program as full root under `PTRACE_TRACEME`, holds it at its exec stop, before the loader or its first instruction, and runs `setgroups`, `setresgid` and `setresuid` inside it as syscalls, each by writing the system call's instruction over the one at the program's entry and putting it back after; then it lets go.
- So it works for static and dynamic programs alike, busybox's among them, and needs nothing in the programs.
- Measured on the a53, aarch64 and armv7, and on x86_64: the programs live with real uid the caller and effective uid 0, no DEFEX line, and stock `passwd` behaves as setuid, changing the caller's own password alone.
- A start that drops the ids after an exec is killed by DEFEX's Safeplace when the program is under `/data`; a preloaded library also works, but leaves static programs out.
- The kernel sets no `AT_SECURE` for such a start, so the loader honours `LD_*`: sud hands every program a clean environment itself.
- On 32-bit ARM, a Thumb program's entry carries bit 0 in its address: sud writes at the even address and checks at each stop that the stop is its own call.

## 4. What the tree holds today

- `usr/bin/su` is bionicbox's stand-in since 12-16: typed by root it starts busybox's `su` itself; typed by any other user it asks sud, which starts it as the kernel would start a setuid file (`bionicbox/src/cmd/su.rs`, its contract and its rig). The ssh `su` of 12-13 is gone, and `test/su-rig.sh` with it.
