# Configuration

Every value andrux reads, where it lives and what holds without it; started 2026-12-13, rewritten 2026-12-16 for Alpine's way, decided that night.

## 1. How a value is kept

- Every value is in Linux's own file and format, read as Linux's own programs read it, Alpine the reference: a login's variables and umask are its shell's own files, `etc/profile` and `etc/profile.d`, not PAM's, systemd's or shadow's, which Alpine's base has none of.
- The door's own keys, those only Android makes needed, are in one file of its own, `etc/enter.conf`.
- A missing file or key means the default below, so every default is visible here.
- Each file is edited as on Linux, by root; a file root writes in `etc` takes `etc`'s label.

## 2. What the door hands every session

Built whole by root at each entry, by the door, `enter` (`bionicbox/src/environ.rs`), and the same for dinit and its services, which `initrc` starts:

| Name | Value |
|---|---|
| Android's own variables | each by its name from AOSP's list and `etc/enter.conf`'s `android` lines, read from Android at each entry |
| `PATH` | the tree's `usr/local/bin` and `usr/bin`, the same for every user, then Android's own `PATH`, which Android's tools need |
| `TMPDIR` | the tree's `tmp`, since Android has no `/tmp` |
| `LANG` | `C.UTF-8`, bionic's one UTF-8 locale |
| `XDG_RUNTIME_DIR` | `run/user/<uid>`, the user's own, 0700, made by the door before the drop and by `initrc` at a new boot |
| `HOME`, `USER`, `LOGNAME`, `SHELL` | the user's |
| the caller's terminal and ssh session | `TERM`, `COLORTERM`, `SSH_TTY`, `SSH_CONNECTION`, `SSH_CLIENT`, and `etc/enter.conf`'s `pass` names |

- The umask is `022`, Linux's own, for every session and for dinit.
- A new home is made `0700`, no setgid, the mode of the table's `home/*` line, `usr/lib/base/layout`, its one value; root's `0700`, the table's `root` line.

## 3. The files

| File | What it sets | Without it |
|---|---|---|
| `etc/profile` | a login shell's `PAGER`, umask and prompt, then every `etc/profile.d/*.sh`: Alpine's own file, its `PATH` line left out, since a fixed one would drop Android's | nothing beyond the door's |
| `etc/profile.d/20locale.sh` | Alpine's: `CHARSET`, `LANG` and `LC_COLLATE`, each kept when already set | the door's `LANG` |
| `~/.profile` | a user's own login variables, read by the shell after `etc/profile` | none |
| `etc/fstab`, a line for the tree's `tmp` of type `tmpfs` | `tmp` in RAM, mounted by `initrc` at boot with the line's options after the table's mode, Linux's own way to opt in | `tmp` on storage, as Alpine's `/tmp`, emptied once a boot by its tmpfiles rule |
| `etc/hostname` | the machine's name, given to the kernel by `initrc` at each new boot, and again once Android's init has written its own over it | `localhost`, Android's own |
| `etc/selinux/targeted/contexts/files/file_contexts` | the SELinux label of every path, set by `setfiles`, whose line its head shows; `touch .autorelabel` in the root has the next start of `initrc` set them all again | a new file takes its folder's label |
| `etc/enter.conf`, `user` | the user `enter` enters when it is given none | root |
| `etc/enter.conf`, `shell` | the shell of a user whose `etc/passwd` line names none, as Android's own users have no lines | busybox's `sh`, `usr/bin/sh` |
| `etc/enter.conf`, `android` | names of Android's own variables handed to every session beside AOSP's | AOSP's list alone |
| `etc/enter.conf`, `pass` | names of variables handed on from the caller, beside the five above | those five alone |
| `etc/enter.conf`, `memory` | the most memory the whole system may use together, as `1500M`, and a third of it more as swap; over it the kernel ends the system's largest process, never one of Android's apps | no limit |
| `etc/solo.conf` | which of Android's services stay while it is stopped, a name a line; `af stop` takes every other. As shipped five, each with what breaks without it: `ueventd`, `watchdogd`, `vold`, `servicemanager`, `adbd` | `af stop` refuses, since it would take what Android can't come back without |

- A command, `enter -c` or a service's, reads no profile, as on Linux: only what the door hands.
- `memory` holds for a session from its next `enter`, and for every service once dinit has started under it; a new value is set for all of them by the next `enter`. Files in RAM, `run` and `/dev/shm`, count too.
- busybox's `sh` reads `/etc/profile` by a path compiled in, which its recipe must point at the tree's `etc/profile`; until it does, a login of busybox's `sh` reads none.

## 4. A user's shell

The door takes the first of these that names one, as Linux takes a user's shell from its line of `/etc/passwd`:

1. `--shell SHELL`, this entry alone.
2. The last field of the user's line in `etc/passwd`, unless it is `nologin`: that is a user no one has taken, whom root enters all the same, by the next of these, and `su` refuses.
3. `etc/enter.conf`'s `shell`: the system's default, for every user whose line names none.
4. busybox's `sh`, `usr/bin/sh`, Alpine's `/bin/sh`.

- A shell that is not there or can't be run is replaced by Android's own `/system/bin/sh`, said, so a wrong value or a tree without its `sh` never locks the way in.
- **Which program is `sh`** is a package's to say, as on Alpine: `busybox-binsh` by default, and `apk add bash-binsh` puts bash in its place, for scripts and for every user whose line names `sh`. bash needs its libraries, busybox needs none: with one of them broken, by an upgrade cut off halfway, no `ssh` login opens whose shell is bash, and the door does not see it either, since the file itself still starts. So root's line names `usr/bin/ash`, busybox's own, from the install on, and root's login opens whatever became of bash (measured 2026-12-30, on Android 18, with a library emptied, the program damaged, and its right to run taken).
- In the minimal preset busybox has no `chsh`: root rewrites the user's line, as Alpine's own answer is (2026-12-16 06:5x). In the recommended preset shadow's `chsh` does it, setuid as on any Linux.
