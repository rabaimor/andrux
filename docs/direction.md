# Direction

Every decision so far, and what is still open; started 2026-11-26.

## 1. Decided

- Rooted phones only: Android completed with Linux's userland and comforts, its own tools first-class; no distribution beside it.
- Every earlier choice of the private prototype is weighed again; none is a default because it exists.
- The root is `/data/andrux`; a link `/andrux` at the top is a documented option for phones whose system partition is writable.
- Configuration is one file per value: `etc/andrux/env/` is exported to every process by the door, `etc/andrux/conf/` is looked up by andrux's tools; a user's own values sit in `~/.config/andrux/` with the same layout.
- Renaming has three tiers: run-time values change any time; where the tree lives is free, since the build scripts hold no path and every binary is compiled with its own system's layout, prebuilt ones for the default layout an option, never the only way; the variable names and the project's name change only by a fork and a full rebuild.
- The foundation builds in no shell and no terminal multiplexer: the door sets the environment and starts the shell the user's configuration names.
- Every identity's `PATH` is andrux's folders, then Android's own, read from the system at run time.
- `su` is andrux's own: from root it enters the door; between other users it goes through a local ssh door, once OpenSSH is in the release: [su](su.md).
- Services run under dinit, by its own names: [services](services.md).
- Packages are Android's: each builds from source on the device itself, for that system's own folders, and a local update rebuilds what is compiled in; building on a faster machine and prebuilt packages are later options: [packages](packages.md).
- Binaries split by who may run them, `usr/bin` for any user and `usr/sbin` for uid 2000 or more; who ships a file is the package manager's record: [layout](layout.md).
- A standard name goes only on a tool that keeps that name's promise.
- Every package is built and configured as on a regular Linux distribution, Arch the reference: its stock config, its defaults, no patch to make it andrux's. andrux's own are only the replacers for what Android's rules make impossible, as `su` and `useradd`.
- Every program is built against Android's own C library, bionic. A small library of andrux's own answers user and group lookups from `etc/passwd` and `etc/group`, and hands every name and number those don't list to bionic, so a stock program finds andrux's users as on Linux.
- Every path of the base has its owner, group, mode and label in one table; what makes a path sets each by a line of its own and reads it back, so nothing is left to what a shell, a folder or a rename gives: [layout](layout.md).
- Every Android user gets a working home on its first `su`, never ahead of time, and goes by its Android name everywhere.
- The default user is `bin`, uid 2, the same on every install; an alias, and another user as someone's default, are always opt-in: [users](users.md).
- The default user's groups follow Linux: what a plain non-root user reaches there, as close as Android allows, and what it lacks there stays opt-in.
- The door is `/data/andrux/usr/sbin/enter`, also reached as `/data/andrux/sbin/enter`, run only by root from any root shell, so every way in works the same, and it never probes the environment it works in.
- Base programs stand without the packages' libraries, static, so a package upgrade can never break the way in.
- The layout follows Linux's own, merged: `bin`, `sbin` and `lib` are links into `usr`, `usr/sbin` kept apart from `usr/bin`; root's home at `/data/andrux/root`, and an empty `usr/local/` for what someone builds by hand.
- andrux defines no variables of its own unless one can't be avoided: the standard names, Android's own, and each tool's own, as dinit's and the package manager's.
- andrux is only the environment: it holds its base, its layout and its docs, and every program of ours is its own project beside it, andrux's musl and the packages' builder with its recipes among them.
- The packages' base is Termux's build system, in a copy of ours, with pacman as the manager, both run on the device itself: [packages](packages.md).
- Built for everyone, tested on a few phones: no default rests on one owner's priorities or one maker's firmware, and the phones it is tested on are where testing starts, never the one target.
- In the default, root owns the base, the door, its parts and `etc/andrux`, so nothing a user can write is run by root; another owner is one value in the table, and hands that user what root runs: [layout](layout.md).
- The door builds every session's environment itself: Android's own variables, each by its name from AOSP's list, read from Android at each entry; `PATH`; `TMPDIR`, the tree's own `tmp`, since Android has no `/tmp`; the terminal's kind and ssh's own; then the values of `etc/andrux/env/` and the user's own. Nothing else of the caller's, of init's or of the root solution's reaches a session, so every way in hands a session the same names, on every phone.
- The door enters every user but root by busybox's `chpst`, a base program, static, its group list taught by patch 0018, his words of 2026-12-14 11:53 and 13:30, busybox alone and no runit: `busybox chpst -u :<uid>:<gid>:<groups>`, numbers alone, so no root tool's `su` is needed and any root shell enters any user, an exploit's passing root included.
- The door reads nothing a user can write before it drops to the entering user. A value that names a folder a user owns, a shell, a `PATH` folder or a library in `etc/andrux/env/`, hands that user what runs in the sessions that read it, root's among them.

## 2. Open

- Where Android's own variables are read on a phone: init's own environment holds few of them, and which process's holds them all is to be measured.

- The default user's exact groups, once each is measured on the phones, and the sound server's user: [users](users.md).

