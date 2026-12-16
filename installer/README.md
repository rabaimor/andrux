# The installer's sources

How `install`, at the top of this repository, is made, and what each file here is; started on 2026-12-08.

## 1. The files

- `install.tmpl`: the list, every step one command with what it must show and its undo; its head says the format.
- `install.sh.in`: the runner around the list: its modes, its way back, and what it reads before any step.
- `install.values`: the two words the list uses: the stage folder, decided, and the release folder, the installer's own, which it finds from its own place.
- `lines.py`: makes the installer from those three, and prints the list for one phone, as plain lines, as JSON for a test rig, or as a page.

## 2. Making the installer

```sh
RELEASE=<release folder> python3 -I -B installer/lines.py script installer/install.tmpl installer/install.values installer/install.sh.in > install
```

- `RELEASE` is the release folder: one folder a processor, `aarch64`, `armv7h` and `x86_64`, each holding `pacman`, its `bootstrap.conf` and the base's four packages, `filesystem`, `andrux`, `openssh` and `pacman`, one file each. The list sums every one of them, so the installer and its folders go out together.
- The base is put in by pacman, from those packages; the installer makes the empty root, the folders pacman needs before it can start, the table's owners, modes and labels, the users' files read back and sshd's host keys.
- That is the release of 2026-12-14, andrux 11. Decided since and not built, each changing the list with the one rebuild: OpenSSH out of the base, a package like any other (2026-12-15); apk in pacman's place (2026-12-16); busybox a base package of its own; the installer taking the main user as one would by hand, a shell and a password with the preset's stock tools (2026-12-16).

It runs `tree/usr/bin/base-layout` under mksh, at `/usr/bin/mksh`, so the base's lines come from the table itself, `tree/usr/lib/base/layout`.
