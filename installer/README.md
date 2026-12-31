# The installer's sources

How `install`, at the top of this repository, is made, and what each file here is; started on 2026-12-08, on apk since 2026-12-20. The `install` committed there is made from these files at each change and names no package's version, so it is always the newest, and fits any folder of packages; `test/installer-current.sh` fails when it is behind.

## 1. The files

- `install.tmpl`: the list, every step one command with what it must show and its undo; its head says the format.
- `install.sh.in`: the runner around the list: its modes and what it reads before any step; each line `#@part NAME` in it is put in as the file NAME beside it, that file's head left out, so the installer is one file:
    - `install-asks.sh.in`: the questions, root's password and a user, as `setup-alpine` asks them, and the passwords, asked hidden and twice, Enter alone skipping one;
    - `install-steps.sh.in`: each step run, with what it fills, shows and asks, and the way back a failed step takes;
    - `install-undo.sh.in`: `--undo` and `--keep`;
    - `install-restore.sh.in`: `--restore` and the end.
- `install.values`: the words the list uses that the installer fills itself: the folder of packages, its busybox for the phone's processor, and its key.
- `build.tmpl`, `build.sh.in`, `build.values`: the same three for `build`, which builds the base on the phone and ends in a folder of packages with its own `install`, below;
- `tools.sh`: makes the folder of tools `build` starts from;
- `order.py`: the recipes a package needs, each after what it is built against, for `build --add` and `tools.sh`;
- `release.sh`: makes the folder of packages from an apk repository, below;
- `lines.py`: makes the installer from those three, and prints the list for one phone, as plain lines, as JSON for a test rig, or as a page; its parts beside it, by topic:
    - `lines_common.py`: the layout's root, the values' words, base-layout run from this tree;
    - `lines_steps.py`: the steps a template's `@` words make;
    - `lines_template.py`: a template read into its entries, the words filled;
    - `lines_page.py`: the page;
    - `lines_script.py`: the installer, the runner's parts put in;
    - `lines_tools.py`: the check of the tools, below.

## 2. Making the release and the installer

```sh
sh installer/release.sh <repository> <private key> <folder> aarch64 base
sh installer/release.sh <repository> <private key> <folder> aarch64 all
```

- `all` takes every package of the repository with the index it has; a name takes that package and what it needs. On the phone, `sh install --packages <folder>`, or `sh <folder>/install` with the installer copied into it, puts the base in from it and leaves it as apk's repository, so `apk add` takes the rest. It needs no variable, no home and no folder it is started in: a root shell with an empty environment will do.

- `apk fetch` takes `base`, the meta package of the minimal base, and every package apk resolves for it from the repository, a folder a processor, as `abuild` makes it; their index is made and signed with the key; the static `apk` and `busybox` come out of their own packages; and `keys/` holds the key's public half, which the installer puts in the root before the first package. `apk` and `abuild-sign` come from `PATH`, and `CBUILD` is set for `abuild-sign`.

```sh
python3 -I -B installer/lines.py script installer/install.tmpl installer/install.values installer/install.sh.in > install
```

- `LAYOUT=<file>` ahead of that line makes the installer of another layout, for packages built for it: the list, the runner and the table all take their folders from the file, `default.layout` without one. It runs on the phone too, by the `python3` a build there has, with Android's own `sh` in mksh's place.
- It first runs `test/size-check.sh` on the whole tree and makes nothing while any source file is past 300 lines, `AGENTS.md`'s rule; its words go to stderr, never into `install`.
- The installer checks the folder against its own `SHA256SUMS`, which finds a copy cut short; whether the packages are their signer's, apk checks by the key in `keys/`. Whoever gives the installer a folder trusts that key.
- The base is put in by the release's own apk, by name, from the release as its one repository; the installer makes the empty root, labels every path by busybox's `setfiles` from the base's own `file_contexts`, reads the users' files back, asks root's password and whether to take a user, on a terminal, and reads the base back.
- `test/installer-asks.sh` proves the questions on a Linux machine, `test/installer-undo.sh` the way back on 8,000 files, its time too; everything else is proven on a phone, or in Google's emulator.

## 3. Building on the phone

```sh
sh installer/tools.sh <repository> <private key> <folder> aarch64 <the recipes' repository> [package...]
```

- On the phone, as root, `sh <folder>/build --layout <file>`: the compiler and `abuild` put in a folder of their own, the base's recipes built in order for that file's root and folders, then the folder of packages and its installer made, `/data/local/build/release/install`, and the tools taken away.
- `--add <package>`, more than one with a comma between, builds those beyond the base too, with what they need, each for the same folders; the folder of tools has to hold their recipes, which `tools.sh` puts in when they are named after its other words. They are remembered, so an update builds them again by itself.
- Only what goes away again is fetched built. The sources come from their own sites, each checked by the sum in its recipe; the key that signs what is built is made on the phone.
- Begun again by the same line, a build that stopped goes on after the last package built. An update is the same line from a newer folder of tools: what changed is built, signed by the same key, for `apk upgrade`. `--undo` takes everything of it away.
- The tools run from the default root alone, so each command sees them there in a view of the mounts of its own; whatever ends it, nothing stays mounted.

## 4. Android 7 to 16

The steps are typed with Android's own tools, as they are in Android 7. What the older ones lack, or take in silence and do otherwise, the release's own busybox does, on every Android, so each gives the same result. Measured on Google's images of 7.0, 8.0 and 9 on 2026-12-22:

| Tool | Android 7 | 8 | 9 |
|---|---|---|---|
| `nsenter` | none | none | none |
| `awk` | none | none | there |
| `sha256sum` | none | there | there |
| `mv -T` | no such option | the same | the same |
| `mv -n` | overwrites | right | right |
| `xargs -r` | runs its command on nothing | the same | the same |
| `readlink` | one name alone | the same | the same |
| `stat -c %C` | prints `?` | the same | the same |

- `lines_tools.py` holds the list and the runner against that table whenever an installer is made, and makes none while a line asks more of Android's own; `test/installer-tools.py` tries it with each such line.
- A path's label is read by `ls -Z`, which all of them have.
- Tried whole on all three in the emulator, on their kernels, 3.10, 3.18 and 4.4: the install, `--undo`, the install again, the start, and `su` by root's password.

`lines.py` runs `tree/usr/bin/base-layout`, as `tree-for-layout.py` writes it for the layout, under mksh, at `/usr/bin/mksh`, so the base's lines come from the table itself, `tree/usr/lib/base/layout`.
