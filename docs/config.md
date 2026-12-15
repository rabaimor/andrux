# Configuration

Every value andrux reads, where it lives and what holds without it; started 2026-12-13.

## 1. How a value is kept

- Every value is in Linux's own file and format, read as Linux's own programs read it; rewritten 2026-12-15, his yes to the sweep's section 2.
- The door's own keys, those only Android makes needed, are in one file of its own, `etc/enter.conf`, as `doas.conf` and `login.defs` are each one program's.
- A missing file or key means the default below, so every default is visible here.
- Each file is edited as on Linux, by root; a file root writes in `etc` takes `etc`'s label.

## 2. The values

| File | What it sets | Without it |
|---|---|---|
| `etc/environment` | every session's variables, `NAME=value` a line, as `pam_env` reads it: `#` and blank lines passed over, a leading `export` and one pair of quotes round the value taken off, nothing expanded | none beyond the door's own |
| `~/.config/environment.d/*.conf` | a user's own variables, the same form, each file in its name's order, a later value winning, as systemd's `environment.d`; nothing expanded | none |
| `etc/login.defs`, `UMASK` | every session's umask, and dinit's | `022` |
| `etc/login.defs`, `HOME_MODE` | a new home's mode, as `useradd -m` gives it; root's stays `0700` | `0700`, as Arch's `login.defs` |
| `etc/login.defs`, `ENV_PATH` and `ENV_SUPATH` | `PATH=a:b`, the system's folders for `PATH`, `ENV_SUPATH` for `root`, `system` and `shell`; Android's own `PATH` always after them, which Android's tools need | `usr/bin`, for every user |
| `etc/security/limits.conf`, `nproc` lines | `<who> <soft, hard or -> nproc <n>`, the ceiling on a user's processes, as `pam_limits` reads it: a user's line over a group's, `@group`, over `*`'s; `root`, `system` and `shell` take none, since their numbers hold Android's own processes | no limit |
| `etc/enter.conf`, `user` | the default user, the one `enter` alone enters | `bin` |
| `etc/enter.conf`, `shell` | the shell of a user whose `etc/passwd` line names none, as Android's own users have no lines | Android's own, `/system/bin/sh` |
| `etc/enter.conf`, `android` | names of Android's own variables handed to every session beside AOSP's | AOSP's list alone |
| `etc/enter.conf`, `pass` | names of variables handed on from the caller, beside `TERM`, `COLORTERM`, `SSH_TTY`, `SSH_CONNECTION` and `SSH_CLIENT` | those five alone |

## 3. A user's shell

The door takes the first of these that names one, as Linux takes a user's shell from its line of `/etc/passwd`:

1. `--shell SHELL`, or `su -s SHELL`: this entry alone.
2. The last field of the user's line in `etc/passwd`: a user changes it with `chsh`, as on Linux.
3. `etc/enter.conf`'s `shell`: the system's default, for every user whose line names none.
4. `/system/bin/sh`.

- A shell that is not there or can't be run is replaced by `/system/bin/sh`, said, so a wrong value never locks the way in.
- The installer and the door write each user's line with an empty shell field, so every user follows the system's default until someone sets one, and a change of the default reaches them all.
- Every program sees the same shell: andrux's lookup library fills an empty field with the system's default, so sshd starts the shell the door would.
- `chsh` is shadow's own, stock, run by root: Linux's rewrites `/etc/passwd` by setuid, and `/data` is mounted `nosuid`, so a user's own `chsh` goes through `su -c chsh`. Until shadow's package is in the release, root edits the line.
