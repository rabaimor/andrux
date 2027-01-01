# su

How a user becomes another on andrux; started 2026-11-26, through sshd from 2026-12-13, by sud from 2026-12-16, and by the kernel itself since 2027-01-01, sud then a package for callers from outside.

## 1. By the kernel, as on any Linux

- On Linux, `su`, `passwd` and `doas` are setuid files: the kernel starts them with the caller's real uid and effective uid 0, and each program applies its own policy, the target's password for `su`, `doas.conf` for `doas`. Here too, each the stock program in `usr/bin`.
- Android mounts `/data` with `nosuid`, which switches setuid files off. That is a flag of the mount, not of the files, so `initrc` mounts the root onto itself at each boot, that one mount without `nosuid`; everywhere else on `/data` nothing changes.
- `initrc --own-mount` makes that mount alone, as root, under a system that runs already: an upgrade from before it asks for it.
- The programs are each package's own: busybox's `su`, `passwd` and `login` in the base; util-linux's or shadow's `su`, OpenDoas, and shadow's `passwd`, `chsh`, `chfn`, `gpasswd` and `newgrp` for who adds them. None of their logic is ours.
- Root needs none of it: root's way in is the door, `usr/bin/enter`, which enters any user.

## 2. From outside: the package sud

- From adb's shell or an app no setuid file serves: Samsung's DEFEX kills an app or adb's shell that one makes root (measured on the a53, a Galaxy A53 on Android 14). A privilege change is always the kernel's act, and user space asks for one in four ways: a setuid file, a process already holding `CAP_SETUID`, a root process starting another, or kernel code. Apps have an empty capability ceiling on every Android, so only the third serves every caller: a root service.
- `sud` is that service, small, under dinit, in a package of its own:

```sh
apk add sud
```

- A caller from outside then types `/data/sysroot/usr/lib/sud/su`, `passwd`, `doas` or `login`: a stand-in, which asks sud to start the program of that name in `usr/bin` as the kernel would start a setuid file, real uid the caller, effective and saved uid 0, the caller's groups. Each program keeps its own policy; sud holds no who-may-become-whom file of its own, and nothing goes through ssh.
- Inside nothing changes when it is added: `su` stays the stock one.
- It also serves a phone that refuses the root a mount of its own; `initrc --check` says which.

## 3. Its start, by ptrace

- sud execs the program as full root under `PTRACE_TRACEME`, holds it at its exec stop, before the loader or its first instruction, and runs `setgroups`, `setresgid` and `setresuid` inside it as syscalls, each by writing the system call's instruction over the one at the program's entry and putting it back after; then it lets go.
- So it works for static and dynamic programs alike, busybox's among them, and needs nothing in the programs.
- Measured on the a53, aarch64 and armv7, and on x86_64: the programs live with real uid the caller and effective uid 0, no DEFEX line, and stock `passwd` behaves as setuid, changing the caller's own password alone.
- A start that drops the ids after an exec is killed by DEFEX's Safeplace when the program is under `/data`; a preloaded library also works, but leaves static programs out.
- The kernel sets no `AT_SECURE` for such a start, so the loader honours `LD_*`: sud hands every program a clean environment itself.
- On 32-bit ARM, a Thumb program's entry carries bit 0 in its address: sud writes at the even address and checks at each stop that the stop is its own call.
