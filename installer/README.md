# The installer's sources

How `install`, at the top of this repository, is made, and what each file here is; started on 2026-12-08.

## 1. The files

- `install.tmpl`: the list, every step one command with what it must show and its undo; its head says the format.
- `install.sh.in`: the runner around the list: its modes and what it reads before any step; each line `#@part NAME` in it is put in as the file NAME beside it, that file's head left out, so the installer is one file:
    - `install-steps.sh.in`: each step run, with what it fills, shows and asks, and the way back a failed step takes;
    - `install-undo.sh.in`: `--undo` and `--keep`;
    - `install-restore.sh.in`: `--restore` and the end.
- `install.values`: the two words the list uses: the stage folder, decided, and the release folder, the installer's own, which it finds from its own place.
- `lines.py`: makes the installer from those three, and prints the list for one phone, as plain lines, as JSON for a test rig, or as a page; its parts beside it, by topic:
    - `lines_common.py`: the layout's root, the values' words, base-layout run from this tree;
    - `lines_steps.py`: the steps a template's `@` words make;
    - `lines_template.py`: a template read into its entries, the words filled;
    - `lines_page.py`: the page;
    - `lines_script.py`: the installer, the runner's parts put in.

## 2. Making the installer

```sh
RELEASE=<release folder> python3 -I -B installer/lines.py script installer/install.tmpl installer/install.values installer/install.sh.in > install
```

- It first runs `test/size-check.sh` on the whole tree and makes nothing while any source file is past 300 lines, `AGENTS.md`'s rule; its words go to stderr, never into `install`.
- `RELEASE` is the release folder: one folder a processor, `aarch64`, `armv7h` and `x86_64`, each holding `pacman`, its `bootstrap.conf` and the base's four packages, `filesystem`, `andrux`, `openssh` and `pacman`, one file each. The list sums every one of them, so the installer and its folders go out together.
- The base is put in by pacman, from those packages; the installer makes the empty root, the folders pacman needs before it can start, the table's owners, modes and labels, the users' files read back and sshd's host keys.
- That is the release of 2026-12-14, andrux 11. Decided since and not built, each changing the list with the one rebuild: OpenSSH out of the base, a package like any other (2026-12-15); apk in pacman's place (2026-12-16); busybox a base package of its own; the installer taking the main user as one would by hand, a shell and a password with the preset's stock tools (2026-12-16).

It runs `tree/usr/bin/base-layout` under mksh, at `/usr/bin/mksh`, so the base's lines come from the table itself, `tree/usr/lib/base/layout`.
