# Direction

Every decision so far, and what is still open; started 2026-11-26, rewritten 2026-12-15 for the decisions of 2026-12-14 and 12-15, every stale line replaced; the decisions of 12-15 01:21 to 01:5x added the same night.

## 1. Decided

### The stance

- Rooted phones only: Android completed with Linux's userland and comforts, its own tools first-class; no distribution beside it, no chroot, no container, no virtual machine.
- Every non-standard part is done the way a proper Linux system does it; a workaround a proper solution would one day replace is replaced now, while it is cheap.
- Default behaviour is as close to Linux's default as it gets; every opinion beyond it, a group, a shell, a service started, is an opt-in, and one owner's choice never changes anyone else's default.
- Native, never redirected: paths outside the root work as Android has them, `/system/bin/sh` among them, and andrux's own are compiled into each program; no interception layer, no overhead.
- Every package is built and configured as on Arch, the reference: stock upstream, stock config, installed but not started until its owner enables it. A question is answered from Arch, never by designing an andrux version.
- Minimal and self-contained: the base stands on dinit and busybox, both static, and nothing else; no ssh, no network, no library, no environment variable required.
- Any root, in any state, gets a complete system: early boot, an exploit's bare shell, recovery, or su in a booted phone; nothing assumes its caller, and no root solution is required.
- The footprint: `/data/andrux` and nothing else on storage, plus what lives in memory and what `initrc` makes again at each boot. No system file is edited and nothing is overlaid.
- The project's name stays out of the core: no `andrux` in a non-optional internal, the name only on optional tools, the installer and the release, which are the distribution's own as `archinstall` is Arch's. `/data/andrux` is only the default root.
- Every opinionated choice is one value, changeable in one place.
- Built for everyone, tested on a few phones: no default rests on one owner's priorities or one maker's firmware.
- No license yet, on purpose, until the project has found its people.

### The tree

- The root is `/data/andrux`, `default.layout`'s `ROOT`; another layout builds another tree. A link `/andrux` at the top is a documented option for phones whose system partition is writable.
- Renaming has three tiers: run-time values change any time; where the tree lives is free, since the build scripts hold no path and every binary is compiled with its own system's layout; the variable names change only by a fork and a full rebuild.
- No hardcoded path in any build script or installer list: `lines.py` reads `ROOT` from the layout file as the recipes do, and `test/layout-guard.sh` builds the base, the seed and the installer for another root and fails on any path of the default left in them; the release step runs it.
- The layout is Linux's own, merged as Arch's: `bin`, `sbin` and `lib` are links into `usr`, and `usr/sbin` is a link to `bin`, one folder for every program; root's home `root`, an empty `usr/local/` for what someone builds by hand.
- `run` and `tmp` are RAM folders, tmpfs, mounted by `initrc` in init's view at each boot, `run` 0755 and `tmp` 1777, so every way in sees them; `tmpfiles --boot` runs once, when `initrc` mounted `run` itself. `tmp`'s size is one value, Arch's default half the RAM.
- `/dev/shm` is made by `initrc` at boot, a tmpfs in Android's own `/dev`, 1777; every other Linux path a program needs is the tree's own, compiled in, musl's `/tmp`, time zones and loader path among them.
- The values are in Linux's own files, each in its own format: `etc/environment` for every session's variables, `~/.config/environment.d/*.conf` for a user's own, `etc/login.defs` for `UMASK`, `ENV_PATH` and `ENV_SUPATH`, `etc/security/limits.conf` for limits, `etc/sud.conf` for su's policy in `doas.conf`'s syntax, and `etc/enter.conf` for the door's own keys that exist because of Android: the main user, the Android variables passed, the caller's variables kept.
- Every Linux system file a program reads is there: `etc/os-release` with `NAME=andrux`, `etc/machine-id` written once at first boot by `initrc`, `etc/shells` with each shell's package adding its line, `etc/hostname` and `etc/hosts` with `localhost`; all but `machine-id` shipped by `filesystem`.
- Time zones: `tzdata` at `usr/share/zoneinfo`; `etc/localtime` set once by the installer from Android's zone, then the owner's, changed as on Linux; nothing follows Android's zone at boot.
- Who ships a file is the package manager's record.

### Users

- Android's fixed users and groups, `system` 1000, `shell` 2000, `inet` 3003 and the rest of AOSP's table, are a `sysusers.d/android.conf` in the base, generated at build from AOSP's own table by AOSP's own naming rules, `tools/android-sysusers.py`, applied by `opensysusers` from a pacman hook whenever a `sysusers.d` file changes, as Arch's sysusers hook does; nothing runs at boot, so `initrc` stays static.
- Apps' users are never written down: the users' library ahead of bionic, `libbionic-passwd`, answers apps' numbers from Android's own `packages.list` at each lookup, as Linux's name service answers users nobody writes down.
- `useradd`, `usermod`, `chsh` and `passwd` are shadow's own, stock, run by root; a non-root `chsh` goes through `su`. The number range for andrux's own users, `UID_MIN` and `UID_MAX` in `login.defs`, is still open.
- Passwords are real, as on every Linux system: shadow's `etc/shadow`, every user locked until a password is set; the installer's opt-in sets the main user's.
- The default main user is `bin`, uid 2, the same on every install, and the installer targets whichever main user is chosen, never `bin` by name; an alias, and another user as someone's default, are opt-in.
- The install puts no user in `wheel` or any other group and changes no shell unless the owner opts in: with a terminal it asks whether the main user may become root, which recommended groups it joins, `media_rw` among them, and its shell; without one, `--wheel`, `--group <name>` and `--shell <path>`. `--restore` keeps every membership and shell the users' data holds.
- `inet` is given to every user, since Android refuses any network socket to a process outside it, where any Linux user may open one; the installer says so.
- Every user goes by its Android name everywhere.

### The ways in

- The entries are `usr/bin/enter`, the door, and `usr/bin/initrc`, the boot entry, both run only by root from any root shell, so every way in works the same; neither probes the environment it works in.
- The door enters init's view and makes none of its own, as a Linux login lands in the system's one view; a mount made in a session is Android's too, as root's mounts are on Linux.
- The door builds every session's environment whole: Android's own variables, each by its name from AOSP's list, read from Android at each entry; `PATH`, the tree's folders, then Android's own; `TMPDIR`; the terminal's kind; `LANG=C.UTF-8`; then `etc/environment` and the user's own. Nothing else of the caller's, init's or the root solution's reaches a session, so every way in hands a session the same names on every phone. Every value a Linux program expects is written to its correct value from Linux's standards, never added after something fails.
- The door enters every user but root by busybox's `chpst`, static, its group list taught by our one patch, `0018`, until upstream decides: `busybox chpst -u :<uid>:<gid>:<groups>`, numbers alone, so no root tool's `su` is needed and any root shell enters any user. No runit.
- The door reads nothing a user can write before it drops to the entering user. A value in `etc/environment` that names a folder a user owns hands that user what runs in the sessions that read it, root's among them.
- `su` is a small root service under dinit, `sud`, our own C program, static against bionic: the client `usr/bin/su` connects to the abstract socket `@<root>/run/su`, checks the server is uid 0, and the service knows its caller by `SO_PEERCRED` and `SO_PEERSEC`, reads `etc/sud.conf`, and starts the door as the target user, on a new pty with a terminal, with the caller's fds handed over without one. Root's `su` is the door itself. Never through ssh.
- su's policy ships as `:wheel *`, with `wheel` empty until someone opts in, so nobody but root switches until the owner says so.
- `sud` is started at every boot by default, being the base's own `su`.
- The only programs of andrux's own design are the replacers Android forces: `su`, `sud` and `enter`; `initrc` starts the system.

### SELinux

- andrux's processes run in domains of its own, Fedora's shape: sessions in `unconfined`, dinit and its services in `unconfined_service`, both allowing everything, a service confined later only for a reason; files keep Android's types.
- The policy is loaded by a small static loader of our own through `/sys/fs/selinux/load`, the only path: no root solution's tool is read or required.

### Services and the base

- Services run under dinit, by its own names: [services](services.md).
- The base is one package, `base`, as on Arch: dinit, busybox, the entries, `sud`, the layout's tools and `filesystem`; base programs stand without the packages' libraries, static, so a package upgrade can never break the way in.
- OpenSSH is out of the base, a package like any other: its sshd stock, started by `dinitctl start sshd` when its owner enables it; Android's variables reach its logins through a drop-in in `etc/ssh/sshd_config.d/` that `initrc` writes at boot, since Linux fills a login's environment through PAM, which Android lacks.
- What Android forces is fixed once, below the packages, never patched in each package.

### Packages

- Every program is built against Android's own C library, bionic; musl only for a program that exists for nothing else. The users' library `libbionic-passwd` answers user and group lookups from `etc/passwd`, `etc/group` and Android's own data, and shadow's own functions, `getspnam` and the rest, from `etc/shadow`, and hands every other name and number to bionic, so a stock program finds andrux's users as on Linux.
- Password hashing is libxcrypt's, as on Arch, yescrypt by default, ported as Arch builds it.
- The packages are PKGBUILDs we host, converted from Termux's recipes and checked, since a conversion on each phone would pay only if it never failed; pacman is the manager. A Termux patch is kept only where Android forces it: the six `TERMUX_USB_FD` patches of libusb, adb and fastboot, which hand a USB device over from the Termux:API app, are gone.
- Two repositories by pacman, one of sources and one of built packages, with the same package names, so anyone can switch between fast and flexible, as the AUR beside Chaotic-AUR.
- The repository of the core packages is `core`, as Arch's; `extra` later.
- Static libraries are dropped from packages, as Arch's `!staticlibs`; a package opts in to ship its own.
- pacman runs as root, and the whole tree has Linux's permissions: no unprivileged app may install anything.
- Every package is built from source; a local update rebuilds what is compiled in.

### Releases

- What any user benefits from ships in the installer and the release, never set up by hand on one phone. The installer is generated from its list, never edited by hand, and proven by its rig before it ships.
- An update of a phone goes through `--undo --keep` and `--restore`; a release that moves a values file moves the owner's values across in one installer step, proven in the same chain.
- His phones take no intermediate release: one update with everything decided here.

## 2. Open

- **The label tool:** the layout table splits into Linux's own, decided: owners and modes into `filesystem` and `tmpfiles.d`, labels into a `file_contexts` file; which tool applies the labels, busybox built with SELinux and its own `setfiles`, or a small script of ours, is open; until then the table and `base-layout` stay.
- **su without a service:** whether a universal way to switch users without a running service exists, for fewer moving parts and nothing that can be killed; until then `sud` stays.
- **`__TERMUX__`:** whether programs keep Termux's build macro.
- Where Android's own variables are read on a phone: init's own environment holds few of them, and which process's holds them all is to be measured.
- The number range for andrux's own users, once Android's reserved ranges are read from his phones' `passwd` and `group`.
