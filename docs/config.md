# Configuration

Every value andrux reads, where it lives and what holds without it; started 2026-12-13.

## 1. How a value is kept

- One value, one file: `etc/andrux/conf/<name>` is looked up by andrux's own tools, `etc/andrux/env/<NAME>` is exported to every session by the door.
- A user's own variables sit in `~/.config/andrux/env/`, the same layout, and win over the system's.
- No value is shipped: a missing file means the default below, so every default is visible here and nowhere else.
- `usr/sbin/andrux-put SRC PLACE` puts a file of values into its place as root, with the owner, mode and label of the table: [layout](layout.md).

## 2. The values

| File under `etc/andrux/conf/` | What it sets | Without it |
|---|---|---|
| `user` | the default user's name, the one `andrux` alone enters | `bin` |
| `shell` | the shell of every user whose `etc/passwd` line names none, and that `useradd` leaves empty | Android's own, `/system/bin/sh` |
| `umask` | every session's umask | `022` |
| `path` | folders for `PATH` between andrux's own and Android's, one a line | none |
| `android` | names of Android's own variables handed to every session beside AOSP's, one a line | AOSP's list alone |
| `pass` | names of variables handed on from the caller, beside `TERM`, `COLORTERM`, `SSH_TTY`, `SSH_CONNECTION` and `SSH_CLIENT` | those five alone |
| `limits/processes` | how many processes a user may hold, `root`, `system` and `shell` excepted | no limit |

## 3. A user's shell

The door takes the first of these that names one, as Linux takes a user's shell from its line of `/etc/passwd`:

1. `--shell SHELL`, or `su -s SHELL`: this entry alone.
2. The last field of the user's line in `etc/passwd`: a user changes it with `chsh`, as on Linux.
3. `etc/andrux/conf/shell`: the system's default, for every user whose line names none.
4. `/system/bin/sh`.

- A shell that is not there or can't be run is replaced by `/system/bin/sh`, said, so a wrong value never locks the way in.
- The installer and the door write each user's line with an empty shell field, so every user follows the system's default until someone sets one, and a change of the default reaches them all.
- Every program sees the same shell: andrux's lookup library fills an empty field with the system's default, so sshd starts the shell the door would.
- `chsh` is andrux's own, as `su` is: Linux's rewrites `/etc/passwd` by setuid, and `/data` is mounted `nosuid`, so andrux's rewrites the line through root. Not built yet; until then root edits the line.
