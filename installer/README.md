# The installer's sources

How `install`, at the top of this repository, is made, and what each file here is; started on 2026-12-08, on apk since 2026-12-20. The `install` committed there is still the last release's, andrux 11 with pacman, until the next one is made.

## 1. The files

- `install.tmpl`: the list, every step one command with what it must show and its undo; its head says the format.
- `install.sh.in`: the runner around the list: its modes and what it reads before any step; each line `#@part NAME` in it is put in as the file NAME beside it, that file's head left out, so the installer is one file:
    - `install-asks.sh.in`: the questions, root's password and a user, as `setup-alpine` asks them, and the steps on the terminal itself;
    - `install-steps.sh.in`: each step run, with what it fills, shows and asks, and the way back a failed step takes;
    - `install-undo.sh.in`: `--undo` and `--keep`;
    - `install-restore.sh.in`: `--restore` and the end.
- `install.values`: the two words the list uses: the stage folder, decided, and the release folder, the installer's own, which it finds from its own place.
- `release.sh`: makes the release folder from an apk repository, below;
- `lines.py`: makes the installer from those three, and prints the list for one phone, as plain lines, as JSON for a test rig, or as a page; its parts beside it, by topic:
    - `lines_common.py`: the layout's root, the values' words, base-layout run from this tree;
    - `lines_steps.py`: the steps a template's `@` words make;
    - `lines_template.py`: a template read into its entries, the words filled;
    - `lines_page.py`: the page;
    - `lines_script.py`: the installer, the runner's parts put in.

## 2. Making the release and the installer

```sh
sh installer/release.sh <repository> <private key> <release folder> aarch64 base
```

- `apk fetch` takes `base`, the meta package of the minimal base, and every package apk resolves for it from the repository, a folder a processor, as `abuild` makes it; their index is made and signed with the key; the static `apk` comes out of its own package; and `keys/` holds the key's public half, which the installer puts in the root before the first package. `apk` and `abuild-sign` come from `PATH`, and `CBUILD` is set for `abuild-sign`.

```sh
RELEASE=<release folder> python3 -I -B installer/lines.py script installer/install.tmpl installer/install.values installer/install.sh.in > install
```

- It first runs `test/size-check.sh` on the whole tree and makes nothing while any source file is past 300 lines, `AGENTS.md`'s rule; its words go to stderr, never into `install`.
- The list sums every file of the release folder, so the installer and its folders go out together.
- The base is put in by the release's own apk, by name, from the release as its one repository; the installer makes the empty root, labels every path by busybox's `setfiles` from the base's own `file_contexts`, reads the users' files back, asks root's password and whether to take a user, on a terminal, and reads the base back.
- `test/installer-asks.sh` proves the questions on a Linux machine; everything else is proven on a phone.

`lines.py` runs `tree/usr/bin/base-layout` under mksh, at `/usr/bin/mksh`, so the base's lines come from the table itself, `tree/usr/lib/base/layout`.
