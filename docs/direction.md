# Direction

Every decision so far, and what is still open; started 2026-11-26, rewritten 2026-12-15 for the decisions of 2026-12-14 and 12-15, every stale line replaced; the decisions of 12-15 01:21 to 01:5x added the same night; rewritten again 2026-12-16 for that night's, 03:15 to 06:33, each with the time of the owner's words; his seven of 07:34 added the same morning.

## 1. Decided

### The stance

- The user's choice comes first, then faithfulness, then minimalism: where andrux must choose for everyone, or leaving a thing out would cost most users, it takes the most faithful path; everywhere else the base is the most minimal and efficient one, and everything beyond it an opt-in, as many as can be offered, so no one's needs start out left out (12-16 05:39:43).
- Rooted phones only: Android completed with Linux's userland and comforts, its own tools first-class; no distribution beside it, no chroot, no container, no virtual machine.
- Every non-standard part is done the way a proper Linux system does it; a workaround a proper solution would one day replace is replaced now, while it is cheap.
- Default behaviour is as close to Linux's default as it gets; every opinion beyond it, a group, a shell, a service started, is an opt-in, and one owner's choice never changes anyone else's default.
- Native, never redirected: paths outside the root work as Android has them, `/system/bin/sh` among them, and andrux's own are compiled into each program; no interception layer, no overhead.
- Alpine is the reference (12-16 06:22:51; Arch until then): a minimal base, stock upstream, stock config, everything heavier a package one adds, installed but not started until its owner enables it. A question is answered from Alpine, then from other distributions, never by designing an andrux version.
- Minimal and self-contained: the base stands on dinit and busybox, both static, and nothing else; no ssh, no network, no library, no environment variable required.
- Any root, in any state, gets a complete system: early boot, an exploit's bare shell, recovery, or su in a booted phone; nothing assumes its caller, and no root solution is required.
- The footprint: `/data/sysroot` and nothing else on storage, plus what lives in memory, what `initrc` makes again at each boot, and the one boot hook file a root solution keeps in its own folder, its owner's: [services](services.md). No system file is edited and nothing is overlaid.
- The project's name stays out of the core: no `andrux` in a non-optional internal, the name only on optional tools, never in a path.
- Our own core, `enter`, `initrc`, `sud` and the stand-ins, is one static multi-call program, bionicbox, in a memory-safe language that compiles to a static binary: Rust, measured linking fully static against bionic on aarch64, armv7 and x86_64 and running on the a53, about 400 to 630 KB stripped (12-16 04:50); assembly is weighed only if no such language can do it (12-16 04:41:53). It adds no extra rebuild of the packages.
- `__TERMUX__` stays defined, final (12-15 01:44:14, confirmed 12-16 05:08:29): taking it away breaks upstream code that reads it as bionic outside an app, for no gain.
- Every opinionated choice is one value, changeable in one place.
- Built for everyone, tested on a few phones: no default rests on one owner's priorities or one maker's firmware.
- No license yet, on purpose, until the project has found its people.

### The tree

- The root is `/data/sysroot`, `default.layout`'s `ROOT` (12-16 07:34; `/data/andrux` until then); another layout builds another tree. The project's name is in no path.
- Renaming has three tiers: run-time values change any time; where the tree lives is free, since the build scripts hold no path and every binary is compiled with its own system's layout; the variable names change only by a fork and a full rebuild.
- No hardcoded path in any build script or installer list: `lines.py` reads `ROOT` from the layout file as the recipes do, and `test/layout-guard.sh` builds the base, the seed and the installer for another root and fails on any path of the default left in them; the release step runs it.
- The layout is Linux's own, merged as Arch's: `bin`, `sbin` and `lib` are links into `usr`, and `usr/sbin` is a link to `bin`, one folder for every program; root's home `root`, an empty `usr/local/` for what someone builds by hand.
- `run` is a RAM folder, tmpfs, mounted by `initrc` in init's view at each boot, 0755, so every way in sees it, with `run/user/<uid>` each user's `XDG_RUNTIME_DIR`; `tmpfiles --boot` runs once, when `initrc` mounted `run` itself. `tmp`, 1777, stays on storage as Alpine's `/tmp`, emptied once a boot by its tmpfiles rule; a line of `etc/fstab` naming it a tmpfs puts it in RAM, Linux's own way to opt in (12-16, the head's plumbing from his Alpine yes).
- `/dev/shm` is made by `initrc` at boot, a tmpfs in Android's own `/dev`, 1777; every other Linux path a program needs is the tree's own, compiled in, musl's `/tmp`, time zones and loader path among them.
- The values are in Linux's own files, each in its own format, as Alpine has them: `etc/profile` and `etc/profile.d/*.sh` for a login's variables and umask, Alpine's own files, `~/.profile` for a user's own, and `etc/enter.conf` for the door's own keys that exist because of Android: the main user, the default shell, the Android variables passed, the caller's variables kept. No PAM, systemd or shadow file is read by the door (12-16). su and doas keep their own policy: no `etc/sud.conf`.
- Every Linux system file a program reads is there: `etc/os-release` with `NAME=andrux`, `etc/machine-id` written once at first boot by `initrc`, `etc/shells` with each shell's package adding its line, `etc/hostname` and `etc/hosts` with `localhost`; all but `machine-id` shipped by `baselayout`.
- Time zones: `tzdata` at `usr/share/zoneinfo`; `etc/localtime` set once by the installer from Android's zone, then the owner's, changed as on Linux; nothing follows Android's zone at boot.
- Who ships a file is the package manager's record.

### Users

- Two presets, the owner's pick at install (12-16 05:39:43, 06:22:51). **Minimal**, the default and the base, Alpine's way: busybox's own `su`, `passwd` and `login`, no PAM, no shadow package; homes made by the door at first entry. **Recommended**, an opt-in: Arch's stack, Linux-PAM, util-linux `su`, OpenDoas, shadow, sshd built with PAM, each a package one could add by hand.
- Every Android user, apps included, is Linux's system account until taken: `nologin` and a locked password; root still enters any of them by the door or `su -s` (12-16 04:04:52, 04:23:34). Taking one is setting its shell and password with the preset's stock tools; its home is made at its first login by the door, the `pam_mkhomedir` way.
- Android's fixed users and groups, `system` 1000, `shell` 2000, `inet` 3003 and the rest of AOSP's table, are named by bionic, and by `libbionic-compat` through it; nothing writes them down (12-16; a generated `sysusers.d/android.conf`, applied by `opensysusers`, until then, dropped since the minimal preset has no shadow for it). `baselayout` starts `etc/passwd` and `etc/group` from Android's own ids, read on the phone at install: root, `system` and `shell`, each with its group, and `inet` naming each but root, and writes no line for an id of Android's that bionic has no name for, AOSP's `sys` before Android 14 among them (12-16 08:07); then Alpine's own fixed lines, `sshd`, 22, the account of sshd's privilege separation, with its group, and the group `nogroup`, 65533, which busybox's `adduser -S` gives an account named with no `-G`. bionic names none of those three numbers (measured on Android 14); 65533 lies in AOSP's block of `AID_PCC_CACHE_GID`, 60000 to 69999, gids that mark PCC's cached data, which bionic names nothing in as of its main branch of 12-16. Nothing runs at boot, so `initrc` stays static.
- Apps' users are never written down: the library ahead of bionic, `libbionic-compat`, answers apps' numbers from Android's own `packages.list` at each lookup, as Linux's name service answers users nobody writes down. Every user `etc/passwd` lacks, apps and Android's named ids alike, is answered as an untaken system account: password field `x`, shell `nologin`, and `!` from `getspnam`; root keeps bionic's home and shell.
- Numbers: system accounts that packages make get 101 to 999, Arch's range, where AOSP defines nothing; people get no range, since every person takes an Android user, so a plain `useradd bob` refuses (12-16 04:04:52). With the recommended preset, an app user's fixed line is stock `useradd -u <n> -g <n> <name>`, its group bionic's already, or `-N`: `useradd -u <n>` alone refuses, its user group needing the people range (measured by stock shadow on the seed builder's ranges, 12-16).
- Passwords are real, as on every Linux system: `etc/shadow`, every user locked until a password is set.
- The default main user is `sys`, uid 3, AOSP's `AID_SYS`, the same on every install (12-16 07:34; `bin`, uid 2, until then), and the installer targets whichever main user is chosen, never `sys` by name. Its lines are the take's, the installer's two appends to `etc/passwd` and `etc/shadow`, as any user's, and `inet`'s line names it as every user's; no line names its group, 3, which stays as bionic names it, `sys` from Android 14, else the number (12-16 08:07). The installer takes it as one would by hand: a shell and a password, set with the preset's stock tools (12-16 05:26:35).
- The installer asks for root's password, as `setup-alpine` does: in the minimal preset busybox's `su` asks for it, and `wheel` gates nothing (12-16 07:34).
- In the minimal preset a user is taken by root writing its two lines, `etc/passwd`'s with its shell and `etc/shadow`'s with `*` or a hash, as on Alpine; busybox's `passwd` then works on it (12-16 06:5x, his A). Measured on the a53: busybox has no `chsh` or `usermod`, its `passwd` and `chpasswd` rewrite only an existing line, so for a user the library answers and no file lists they report success and write nothing, and `adduser` refuses the name as in use. Key-only ssh login is `*`, written by `chpasswd -e`; `passwd -u` on a bare `!` leaves an empty field, no password, and busybox's su then asks for none, so a locked user is never unlocked by `-u`.
- Aliasing a user is a toolbox script, never the core (12-16 04:04:52).
- The install puts no user in `wheel` or any other group and changes no shell unless the owner opts in: with a terminal it asks whether the main user may become root, which recommended groups it joins, `media_rw` among them, and its shell; without one, `--wheel`, `--group <name>` and `--shell <path>`. `--restore` keeps every membership and shell the users' data holds.
- `inet` is given to every user, since Android refuses any network socket to a process outside it, where any Linux user may open one; the installer says so.
- Every user goes by its Android name everywhere.

### The ways in

- The entries are `usr/bin/enter`, the door, and `usr/bin/initrc`, the boot entry, both run only by root from any root shell, so every way in works the same; neither probes the environment it works in.
- The door enters init's view and makes none of its own, as a Linux login lands in the system's one view; a mount made in a session is Android's too, as root's mounts are on Linux.
- The door builds every session's environment whole: Android's own variables, each by its name from AOSP's list, read from Android at each entry; `PATH`, the tree's `usr/local/bin` and `usr/bin` for every user, then Android's own; `TMPDIR`; `LANG=C.UTF-8`; `XDG_RUNTIME_DIR`; the terminal's kind; umask 022; then the login shell reads `etc/profile` and the user's own `~/.profile`. Nothing else of the caller's, init's or the root solution's reaches a session, so every way in hands a session the same names on every phone. Every value a Linux program expects is written to its correct value from Linux's standards, never added after something fails.
- The door enters every user but root by setting its uid, gid and groups itself, a part of bionicbox's `enter`, numbers alone, so no root tool's `su` is needed and any root shell enters any user. No patch of ours in busybox: the `chpst` patch `0018`, which taught it runit's group list, is dropped (12-16 07:34). Stock busybox `chpst -u` takes one user and one group, and refuses the door's `:<uid>:<gid>:<groups>` as an unknown user; so until bionicbox's `enter` is built, the shell door drops by the patched `chpst` in test builds alone, and no release ships it. No runit.
- The door reads nothing a user can write before it drops to the entering user. A line of `etc/profile` that names a folder a user owns hands that user what runs in the login shells that read it, root's among them.
- The default shell is busybox's `sh` at `usr/bin/sh`, Alpine's `/bin/sh`, for every user whose line names none; Android's own `/system/bin/sh` takes its place only when it is not there, so the way in never locks (12-16). A new home is `0700`, no setgid, the one value of the table's `home/*` line (12-16 07:47, his call; `2755`, busybox's `adduser`'s, from 07:0x until then; busybox fixes its own in code, `chmod 02755`, with no config option); root's `0700`.
- `sud` is setuid as a service (12-16 04:41:45): a small root service under dinit starts the stock setuid programs, busybox's `su` and `passwd` in the minimal preset, util-linux `su`, OpenDoas and shadow's `passwd`, `chsh`, `chfn`, `gpasswd` and `newgrp` in the recommended one, as the kernel would start a setuid file: real uid the caller, effective and saved uid 0. Small stand-ins in `usr/bin`, part of bionicbox, ask it; none of the programs' logic is ours. Never through ssh. A setuid file can't serve: Samsung's DEFEX kills an app or adb's shell that one makes root (measured on the a53).
- sud's start is by ptrace (12-16 05:26:35): the program is exec'd as full root, held at its exec stop before the loader or its first instruction, and the caller's groups, gids and uid are set inside it as syscalls, then it is let go; it works for static and dynamic programs alike, busybox's `su` and `passwd` included, with nothing in the programs. Measured on the a53, aarch64 and armv7, and on x86_64: they live with real uid the caller and effective 0, no DEFEX line, and stock passwd behaves as setuid, its own password only. A start that drops the ids after an exec under /data is killed by DEFEX's Safeplace; a preloaded library does it too, but leaves static programs out. The kernel sets no `AT_SECURE` for such a start, so the loader honours `LD_*`: sud hands every program a clean environment itself. On 32-bit ARM a Thumb pc carries bit 0, and sud checks at each entry stop that the stop is its own call.
- sud's list (12-16 08:0x): `usr/lib/sud/<name>` is a link to the real program, shipped by its package, so nothing is parsed; sud honours it only as the kernel would on a mount without `nosuid`, a root-owned target with the setuid bit, or the setgid bit for its group. Packages keep their stock modes.
- How a stand-in reaches sud (12-16 08:4x, measured on the a53): an abstract socket named by the tree's own `run/sud/socket`, since adb's `shell` domain may write no socket file under `/data`; a stand-in sends nothing to a holder that is not root. sud takes the caller as the kernel took it at its `connect`, `SO_PEERCRED` and `SO_PEERGROUPS`, and its real numbers from an `SCM_CREDENTIALS` message the stand-in sends, which the kernel checks (12-19, in place of refusing a caller whose real and effective numbers differ).
- The shell door is retired (12-16): `enter`, `initrc`, `sud` and the stand-ins are bionicbox's, its rigs `test/enter-rig.sh` and `test/kernel-rig.sh`, its mutants `test/enter-mutants.sh`.
- The only programs of andrux's own design are what Android forces: `sud` and its stand-ins, `enter` and `initrc`; `su`, `doas` and the users' tools are stock (12-16).

### SELinux

- andrux's processes run in domains of its own, Fedora's shape: sessions in `unconfined`, dinit and its services in `unconfined_service`, both allowing everything, a service confined later only for a reason; files keep Android's types.
- The policy is loaded by a small static loader of our own through `/sys/fs/selinux/load`, the only path: no root solution's tool is read or required.
- Labels are applied by busybox's own `setfiles`, `CONFIG_SELINUX` and `CONFIG_SETFILES`, no patch, from a `file_contexts` file; owners and modes go into `baselayout` and `tmpfiles.d` (12-15 03:28).
- sud's own domain, once confined, needs `process ptrace` on what it starts, and on the new domain when the exec transitions (inferred from SELinux's exec rules, not measured).

### Services and the base

- Services run under dinit, by its own names: [services](services.md).
- One boot entry, `initrc`, called by each root solution's own early hook, documented in [services](services.md): a root solution runs it once `/data` is mounted, and `initrc` returns once dinit answers, so a hook that waits is held for a moment only (12-16 07:34).
- The base is one package, `base`: dinit, busybox, bionicbox, the layout's tools and `baselayout`; base programs stand without the packages' libraries, static, so a package upgrade can never break the way in.
- OpenSSH is out of the base, a package like any other: its sshd stock, started by `dinitctl start sshd` when its owner enables it; Android's variables reach its logins through a drop-in in `etc/ssh/sshd_config.d/` that `initrc` writes at boot, since without PAM nothing else fills a login's environment; the recommended preset builds it with PAM. A non-PAM sshd refuses key login to any user whose `etc/shadow` field starts with `!`, and lets `*` in (measured, Arch's OpenSSH 10.6p2).
- What Android forces is fixed once, below the packages, never patched in each package.

### Packages

- Every program is built against Android's own C library, bionic; musl only for a program that exists for nothing else. One library, `libbionic-compat`, linked ahead of bionic in every package, holds everything bionic lacks that a Linux program expects, and a gap found later is fixed in it, never by a rebuild of the packages; today it answers user and group lookups from `etc/passwd`, `etc/group` and Android's own data, and shadow's own functions, `getspnam` and the rest, from `etc/shadow`, and hands every other name and number to bionic, so a stock program finds andrux's users as on Linux.
- Password hashing in the recommended preset is libxcrypt's, yescrypt by default, ported as Arch builds it; the minimal preset's is busybox's own.
- The packages are PKGBUILDs we host, converted from Termux's recipes and checked, since a conversion on each phone would pay only if it never failed. The manager is apk and the builder abuild, Alpine's, in place of pacman and makepkg (12-16 06:33:10, "this is now the most obvious yes, this isn't arch, it doesn't has to be arch"); apk 3.0.12 links fully static against bionic with no patch (measured 12-16); pacman ships until the switch is built. A Termux patch is kept only where Android forces it: the six `TERMUX_USB_FD` patches of libusb, adb and fastboot, which hand a USB device over from the Termux:API app, are gone.
- Two repositories, one of sources and one of built packages, with the same package names, so anyone can switch between fast and flexible, as the AUR beside Chaotic-AUR.
- Alpine's names (12-16 07:34): the repository of the base packages is `main`, the package of the base's own files is `baselayout`, and no package is named `andrux`.
- The oldest Android supported is API 24, Android 7.0: every program and package is built for it (12-16 07:34).
- The repository's index is signed by a project key, its owner's, and the installer carries the key's public half, so a phone trusts the repository from its first install, as Alpine's `alpine-keys` does (12-16 07:34).
- Static libraries are dropped from packages, as Arch's `!staticlibs`; a package opts in to ship its own.
- The package manager runs as root, and the whole tree has Linux's permissions: no unprivileged app may install anything.
- Every package is built from source; a local update rebuilds what is compiled in.

### Releases

- What any user benefits from ships in the installer and the release, never set up by hand on one phone. The installer is generated from its list, never edited by hand, and proven by its rig before it ships.
- The installer's reference is `setup-alpine`: small scripts, each one step and each runnable alone, which the whole install calls in order (12-16 07:34).
- An update of a phone goes through `--undo --keep` and `--restore`; a release that moves a values file moves the owner's values across in one installer step, proven in the same chain.
- His phones take no intermediate release: one update with everything decided here.

## 2. Open

- **apk's switch:** from its measurement, one layout patch for apk's config path, its `force-no-chroot`, and how install scripts run with no chroot; the preset's form under apk, a meta package, a `world` file or the installer's list; the one rebuild waits on the switch.
- **The boot hook's file:** whether the installer writes it, an opt-in since it lies outside the root, or the owner places it by the documentation alone; and which early hook a phone with no root solution's boot folder uses.
- Where Android's own variables are read on a phone: init's own environment holds few of them, and which process's holds them all is to be measured.
