# bionicbox

The design of andrux's own core, one static program; written 2026-12-16 08:1x, before the build. Its record of decisions is [direction](direction.md).

## 1. What it is

- One static multi-call program in Rust, linked fully static against bionic's `libc.a`: Rust 1.100.0, the builder's pinned toolchain, and the NDK r30's clang as linker, `--target=<triple>24`, `+crt-static`, `panic=abort`, `opt-level=s`, stripped; `libc.a`'s own `rust_eh_personality` made local in a copy, and compiler-rt's builtins added, as measured on 12-16 04:47.
- aarch64, armv7 and x86_64; the x86_64 build runs on a Linux machine, which the rigs use.
- Only Rust's standard library: no crate, nothing fetched. bionic's functions are declared by hand from the NDK's headers.
- Its name is the program's name, `usr/bin/bionicbox`. Each command is a link to it, and it picks the command by the name it was started as, or by its first word, `bionicbox enter …`. The names are written once, in `main.rs`'s table: `bionicbox --list` prints them, as `busybox --list` does, and `build.sh` writes them to `bionicbox.links`, which a package links.
- Every path is compiled in. `build.rs` reads the layout file, `default.layout` or the one `LAYOUT` names, as every recipe does, so nothing finds a path at run time.

## 2. Its commands

| Command | Replaces | What it does |
|---|---|---|
| `enter` | `usr/bin/enter`, `usr/lib/base/environ.sh`, `users.sh` | the door: the same words and behaviour, its three stages one process |
| `initrc` | `usr/bin/initrc` | the boot entry: the same words and behaviour |
| `sud` | nothing | setuid as a service, run by dinit as root, for callers from outside the root's own mount; a package of its own, `sud`, with its stand-ins `usr/lib/sud/su`, `passwd`, `doas` and `login`: each asks sud to start the stock program of its name |
| `af` | nothing | Android's userspace stopped through init and started again, a timed return by default; Android framework's two letters, as `am` and `pm` have theirs (12-22) |

`base-layout` stays a shell script: it is the installer's tool, run once before any of this exists.

## 3. Modules

- Each command is a module of `src/cmd/`, and opens with its `//!` doc: what it does, its contract, and what its rig proves (12-16 08:30). Notes elsewhere link to those docs and never copy them. A file that grows splits by topic into a folder of parts, which costs nothing in the built program.
  - `cmd/enter/`: `mod.rs` the words, who calls and the way into init's view; `user.rs` the user; `inside.rs` the home, the environment, the groups, the drop and its read-back; `landed.rs` the session's start.
  - `cmd/initrc/`: `mod.rs` the checks and dinit's start; `labels.rs` the tree's SELinux labels put back; `ram.rs` the root's own mount, the boot's RAM folders, `run/user`, `/dev/shm` and `machine-id`; `hostname.rs` the machine's name, set again after Android's init; `sshenv.rs` sshd's environment; `down.rs` a restart of the phone heard, `initrc --phone-down`, the service `phone-down`'s own process.
  - `cmd/sud/`: `mod.rs` the service and the words of a connection; `request.rs` what is asked, read whole and checked; `start.rs` the fork, the exec and the guards; `ptrace.rs` the ids set inside the program, one part for each processor: aarch64 by `PTRACE_GETREGSET`, armv7 and x86_64 by `PTRACE_GETREGS`, as `ptstart.c` and `ptstart-x.c` do; `watch.rs` the program's stops and its end.
  - `standin/`, sud's other side, one for every name: `mod.rs` the contract and the request, `term.rs` the caller's terminal, `relay.rs` what passes between it and the program.
  - `cmd/android/`, the command `af`: `mod.rs` the words, the kept roles and the work apart from its caller; `plan.rs` init's services and the phone's fatal marks; `stop.rs`, `start.rs`; `watchdog.rs` the watchdogs fed meanwhile; `network.rs` the kernel's network left as Linux has it; `storage.rs` who stands in the shared storage; `solo.rs` dinit's service for that time; `record.rs` what the stop took and its timer.
- Beside them, what they share: `conf` (`etc/enter.conf`), `environ` (`environ.sh`'s rules; Android's variables out of its init's own files, 12-22), `os/` (the compiled-in paths, the acts, the ids read back, leaving Android's process group, the limit on the system's memory, the root mounted onto itself), `say` (lines to the error output, `--verbose`, `--guide`), `sys/` (bionic's functions and the kernel's calls declared by hand, their numbers and the form of C's structs read out of the NDK's headers as each target is built, by `numbers.c`, the socket's in `sock.rs`, the terminal's in `tty.rs`, `poll` and held signals in `event.rs`, Android's properties in `props.rs`), `table` (`usr/lib/base/layout`), `users` (`etc/passwd` and `etc/group`, a line it can't take passed over and said).
- `main.rs` picks the command and refuses an unknown name.

## 4. The door in one process

- The shell door started itself three times: once with an empty environment, once in init's view by `nsenter`, and once as the user by `chpst`. Its internal words (`--in-init`, `--landed`, `--has-c`, `--dir-id`) and `ENTER_*` variables carried values between those starts. bionicbox needs none of them: a static program reads no caller variable before its first instruction.
- Its order:
  1. It reads its caller's uid; root alone goes on.
  2. It reads the user.
  3. It runs `setns` into `/proc/1/ns/mnt` unless it already stands there, then checks it does.
  4. It makes the home if missing, with the table's mode, and `run/user/<uid>`.
  5. It builds the environment whole.
  6. It sets `oom_score_adj` 0.
  7. It drops: `setgroups` with the whole list, then `setresgid`, then `setresuid`.
  8. It reads the drop back from `/proc/self/status`; a mismatch ends the entry.
  9. As the user: umask 022, the home, `etc/skel` copied on a first entry, `--dir` kept when it is the same folder.
  10. It runs `execve` of the shell with the built environment and nothing else.
- What changes for a user: nothing. The words, the messages, the environment and the exit codes stay the shell door's.
- The groups: the line's group, then each group of `etc/group` naming the user; for a user with no line, its own group and `inet`, 3003. Patch 0018 and `chpst` are no longer used.

## 5. sud

- dinit starts it as root, as the service `sud`. It listens on an abstract socket named by the tree's own `run/sud/socket`, `@/data/sysroot/run/sud/socket` by default, which any user may reach, as anyone may run a setuid file. No file: on the a53 on 12-16, adb's `shell` domain was refused `write` on a socket file under `/data`, labelled `media_rw_data_file` or `shell_data_file`, and reached an abstract socket held by root in KernelSU's domain, as did an app's uid; an abstract name has no file label, only `connectto` against the listener's domain. The tree's path as the name keeps two trees apart.
- An abstract name is anyone's to take first, so a stand-in sends nothing to a holder that is not root, by `SO_PEERCRED` on its own end.
- A stand-in run by root starts its program directly, as a setuid file run by root would. A stand-in run by anyone else connects and sends:
  - its own words;
  - its terminal's kind and its umask;
  - its standard input, output and error, and its working folder, as open files over the socket (`SCM_RIGHTS`);
  - with a terminal, a new one for the program, below;
  - its pid, real uid and real gid as `SCM_CREDENTIALS`, which the kernel lets through only from a process that holds them: its own pid, a uid and a gid among its real, effective and saved ones (unix(7)); any other is refused at the send, `EPERM`.
- sud reads the caller from the socket as the kernel took it at the caller's `connect`: its effective numbers by `SO_PEERCRED`, its groups by `SO_PEERGROUPS` (Linux 4.13), and its real numbers from the request's `SCM_CREDENTIALS`, the kernel's check on them; nothing is read by pid. A kernel before 4.13 keeps no groups with a socket: there the caller sends its own `/proc/self/status` open beside its request, and sud reads them in it once the kernel's numbers show it is no other file; an open one stays its opener's, so a pid used again never answers for the caller (12-22). The request's sender must be the process that connected, the two pids alike and neither 0, so a socket handed to another process is refused. A caller whose real and effective numbers differ keeps its real ones, as a setuid start keeps them (12-19, in place of the refusal of 12-16 08:3x, when the socket vouched only for the effective ones). sud's listener sets `SO_PASSCRED`, so a sender that states nothing still brings its real numbers, the kernel's own.
- Since 2026-12-31 the root is a mount of its own without `nosuid`, and inside it the kernel starts `su`, `passwd`, `doas` and `login` itself. sud is for whoever calls from outside, adb's shell or an app, and a package one adds: `apk add sud`, then `usr/lib/sud/su` in place of `usr/bin/su`.
- The program for a name is the tree's own of that name, `usr/bin/<name>`; nothing is parsed. A stand-in is a link to bionicbox in `usr/lib/sud`; for another setuid program, as `chsh`, one more link there is enough (2027-01-01; until then the folder held the programs and the bin the stand-ins). sud starts the target only as the kernel would on a mount without `nosuid`: root-owned with the setuid bit gives effective and saved uid 0; the setgid bit gives the file's group as effective and saved gid; a bit not set leaves that side's effective number the caller's; neither, and sud refuses. Packages keep their stock modes, 4755 and the rest.
- The start, per `ptstart-x.c`:
  - Each start is a process of its own, in a session of its own, so an end of sud, for an upgrade, ends no session running through it.
  - It forks a child, which enters the caller's working folder, asks to be traced, stops itself, and execs the program as full root.
  - sud holds the program at its exec stop and makes three calls inside it as syscalls: `setgroups` with the caller's groups, `setresgid` with the caller's gid three times, and `setresuid` with the caller's uid, 0, 0. It restores the instruction and registers, then lets the program go.
  - At each stop sud checks that the program counter is its own injected call. On 32-bit ARM a Thumb pc carries bit 0, so it compares the even address.
- **Until the three calls have run the program is full root, and a tracer that ends lets it go on:** a `su` with real uid 0 asks for no password. Two of the kernel's guards overlap up to then, so sud's process and the program end together: `PR_SET_PDEATHSIG` from the child's first steps, and `PTRACE_O_EXITKILL`, set while the child stands stopped before its exec. The caller holds the other side of the program's terminal, so sud's process ignores that terminal's keys and hangup before it takes it, and the program's group is put in front only once its ids are the caller's.
- The terminal: a process keeps the session it was forked in, so the caller's own terminal can't be the program's. As sudo and `run0` do, the stand-in opens a pair, hands its terminal side over as the program's, and passes on what comes on either side; sud's process leads the session, the program is a job in it. Keys, size, Ctrl+C, Ctrl+Z, `fg` and `bg`, pipes and files beside it work as with a setuid file, and `/dev/tty` opens. What the program leaves running lives on, and loses that terminal once the stand-in ends.
- A request says its own length: a socket hands on a long one in parts, and a command cut short would run as another one.
- Every signal's handling is the default in the program, as at a fresh login, never sud's own.
- The environment is clean, built by sud: `PATH` the tree's then Android's, `TERM` the caller's, `LANG`. Nothing else, `LD_*` above all, since the kernel sets no `AT_SECURE` for this start.
- The stand-in passes SIGHUP, SIGINT, SIGQUIT, SIGTERM and SIGTSTP on to sud, which hands them to the program; one it came with ignored it leaves so, for `nohup`. It ends as the program does, by its exit code or by its signal.
- Never through ssh; no logic of su's or passwd's is ours.
## 6. What the rigs need

- `test/enter-rig.sh` keeps its cases and their checks. The program under test becomes the x86_64 bionicbox built with the Cargo feature `rig`, which exists in no release:
  - **Paths:** the compiled-in root and Android's paths (`/system/bin`, the `/proc` of other processes such as zygote's) are read from one variable, `BIONICBOX_RIG`, the rig's folder. `/proc/self` and init's view stay the kernel's.
  - **A trace:** each act is written to the rig's log in the line the shell door ran, so the cases' `has "$RIG/log" …` checks carry over with small edits. Example: the drop's line is `drop 3 3 3003 1023`, not `chpst -u :3:3:3003:1023`.
  - **Faults:** a stand-in that failed on purpose becomes a fault the `rig` build reads from the rig, as the mutant chpst that keeps root.
- So the logic rig, like the shell door's, simulates the kernel: the `rig` build's acts go through a stand-in layer that writes the same log lines and reads the same fault files as the stand-in programs did, its `/proc` the rig's.
- A second rig, `test/kernel-rig.sh`, proves the kernel's part, on this machine's kernel or, with `RIG_KERNEL=3.10`, on one made to answer as an older Android's (`test/old-kernel.c`): a release-shaped x86_64 build, compiled for `test/kernel-rig.layout`'s scratch root, run for real in a phone in miniature on a Linux machine: `unshare --user --map-root-user --map-auto --setgroups allow --pid --fork --mount-proc --mount`, a tmpfs mounted `nosuid` over the root as Android's `/data`: `setns`, `setgroups`, the drop, the read-back and sud's start, the kernel's, not a log's. 98 checks, all green on 12-22, in a network namespace of its own besides, where sud's abstract socket lives apart from the machine's. The door's part, its shell a plain copy of `test/sud-ids.c`:
  - root from another view of the mounts, a tmpfs on `/mnt` there alone, lands in init's view as `sys`, uid, gid and saved alike 3, groups `3 1023 3003` from `etc/group`; its home made 0700 and its own, `run/user/3` 0700, `etc/skel` copied; the environment whole, `TERM` the caller's and nothing else of it;
  - a second entry keeps the home and copies no skel; an app by number, 10123, gets bionic's name `u0_a123`, its own group and inet; root enters with no drop; uid 2000 is refused;
  - `--dir` keeps the same folder and refuses one of the other view alone; `--guide` shows `setpriv --reuid=4 --regid=4 --groups=4 --` and makes nothing.
- The rig's own cases are numbered, 1 to 44, with gaps. Cases that test only the three starts retire, each named in the rig's head: case 2 (the internal word typed by hand), 27 (initrc's internal word), and the parts of 12 and 41 about re-starting. Case 40's mutant chpst becomes a fault.
- `test/enter-mutants.sh`: each row takes one guard out of a copy of `bionicbox/`, an exact text found once replaced, rebuilds it by a quick profile, the `rig` build for `enter-rig.sh` or the `kfault` build for `kernel-rig.sh`, and names the case that must then fail; a row that does not build is a fault of the row. The base-layout rows stay `sed` edits of the shell tool. Rows of the three-start relay retired with it, each named in the file's head.
- `test/extern-check.py`: each function declared by hand held against the NDK's own prototype for the three processors: as many arguments, each as wide, variadic or not. A struct is held against C's by the compiler at every build, its size and each field's place and width.
- `test/su-rig.sh` retires with the ssh su. `test/kernel-rig.sh` runs sud and the stand-ins in the same sandbox, its stock busybox built for its root by hand, `RIG_BUSYBOX`, until the base recipe builds an x86_64 one:
  - a caller's ids and groups reach a setuid program, `test/sud-ids.c`, as `2000 0 0 / 2000 2000 2000 / 1015 3003`, and a setgid one with the file's group; neither bit, or not root's, refused;
  - only `LANG`, `PATH` and `TERM` reach it, `LD_PRELOAD` never; its input, folder and exit code are the caller's; SIGINT goes on, and the stand-in killed hangs it up;
  - a caller with real uid 2000 and effective 2001 keeps its real 2000 into a setuid program, and its effective 2001 into a setgid one; uid 2000 stating uid 0 is refused by the kernel at the send, and stating its own is started (`test/sud-client.py`);
  - the connector's pid reused, by `ns_last_pid`, by a process that sends on its socket brings the connect's groups, never its own; a request sent by another process than the connector is refused;
  - a name with a `/`, a dot first or a space, or with no program in the bin, refused;
  - each injected call failed by the kernel itself, through the build feature `kfault`, ends the start with nothing run and nothing left;
  - root's stand-in starts the program directly;
  - a stock busybox `su` and `passwd`, built for the rig's root: `su` asks the target's password and refuses a wrong one, `passwd` changes only the caller's own and keeps `shadow` root's 600.
- `test/layout-rig.sh` and `layout-guard.sh`: the guard builds bionicbox for another root and fails on any string of the default left in the binary.
- On the a53, after the rigs:
  - an app's uid and uid 2000, each through sud into stock busybox `su` and `passwd`: `su` asks the target's password, and `passwd` changes only the caller's own;
  - the door's entry as `sys` and as an app, with `inet` and `media_rw` read back, a socket opened, and shared storage listed.

## 7. Its package

- The recipe `main/bionicbox` builds it from this tree's `bionicbox/`, installs it as `usr/bin/bionicbox`, links each name of `bionicbox.links` beside it, and ships dinit's services for `phone-down`, enabled at the first install, and `dinit-user`, installed alone. Its subpackage `sud` holds the link `usr/bin/sud`, the service, enabled when it is added, and the four stand-ins.
- busybox's `su`, `passwd` and `login` are links in `usr/bin` to `busybox.suid`, the setuid program of `busybox-suid`; busybox's trigger makes them, as Alpine's does.
- An upgrade from before r25 asks `initrc --own-mount`, so `su` and the others work at once, with no restart, and takes the service `sud` away, unless the package is added.
