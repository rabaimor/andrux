# Layout

The tree under `/data/sysroot`; started 2026-11-26, merged into `usr` on 2026-11-27; `etc` and `tmp` brought in line with Alpine's way, 2026-12-16.

## 1. The tree

```text
/data/sysroot/
  bin -> usr/bin    sbin -> usr/bin    lib -> usr/lib     three links
  usr/bin/    every program, the door and the boot entry among them
  usr/sbin -> bin   a link, so a path through sbin still works
  usr/lib/    libraries; usr/lib/base/ holds the door's own parts
  usr/share/  usr/include/   the packages' own
  usr/local/  what someone builds by hand, outside the package manager
  etc/        configuration
  etc/passwd  etc/group   the users and their groups, in Linux's own formats,
                          written at install from Android's own ids
  etc/profile  etc/profile.d/   a login's variables and umask, Alpine's own
  etc/enter.conf      the door's own keys
  etc/skel/           the template of a new home
  var/      state, logs, the package database
  run/      sockets and pid files, a RAM folder mounted by initrc at each boot;
            run/user/<uid> each user's own, XDG_RUNTIME_DIR
  tmp/      open to every user, sticky, on storage as Alpine's /tmp, emptied
            once a boot; in RAM when a line of etc/fstab names it a tmpfs
  root/     root's home
  home/     every other user's home, made on its first entry
  system/   the tree of an optional overlay of Android's system partition,
            named after it; not the base's, and nothing makes it yet
```

## 2. Why each part is where it is

- `/data` is where root solutions keep their own trees, `/data/adb`.
- Every program is compiled with these folders from the system's layout file, `default.layout` for this tree, as Linux's packages carry `/usr` and `/etc`; another root is a rebuild from that system's own layout file, and the installer can't choose another root yet.
- The layout is the merged one of today's Linux: `bin`, `sbin` and `lib` are links into `usr`, and `usr/sbin` is a link to `bin`, one folder for every program, as Arch has had it since 2013.
- Which files are andrux's own and which a package's is the package manager's record, not a folder.
- The door, `usr/bin/enter`, also reached as `sbin/enter` and `usr/sbin/enter`, is run only by root, from any root shell, so every way in works the same.
- Base programs stand without the packages' libraries, so a package upgrade can never break the way in: with `lib` a link to `usr/lib`, no folder could keep the two apart.
- What only root may run is told by its own refusal, as on Arch, never by a folder of its own.

## 3. One table for every path

- Every path of the base stands in one table with its kind, owner, group, mode and label: `tree/usr/lib/base/layout`.
- `system/` is no path of the base: no line of the table names it and nothing of andrux makes it, so it will keep the owner of whoever makes it.
- A package gives each path its owner and mode, as on any Linux. The label comes from `etc/selinux/targeted/contexts/files/file_contexts`, where a Linux with SELinux keeps it, set once by busybox's `setfiles` when the base is in; a file made later takes its folder's. The installer then reads all four back against the table (2026-12-22). Nothing is left to a default: on one phone a root shell made a new folder 700 and on another 755, and a renamed file keeps its own label, each measured.
- `usr/bin/base-layout` puts the table to work: `lines` prints every line that makes a tree as the table has it, `undo` the lines that take it away again, `read` the lines that read one back, `expect` what those must print, and `check` reads a tree back itself and names each difference. None of its words writes.
- `tree/` and its table stand as the default layout has them. For another layout file, `tree-for-layout.py` writes both anew as a package is built: each file in that layout's folder, the paths in it told the same, the table's links leading from where they then lie. `test/tree-for-layout.sh` tries it.
- `etc/passwd` and `etc/group` are written, not shipped: the installer's two lines for each run `base-layout passwd` or `group` on the phone, so the ids are that phone's own, and put the file in place only when none is there; from then on it is the system's, as on Linux. The door writes neither: a user no line lists, an app's among them, is answered by `libbionic-compat` from Android's own ids, its home `home/<name>`, and the door makes only that home, at its first entry. A user is taken by root writing its two lines, `etc/passwd`'s and `etc/shadow`'s, in the minimal preset, as on Alpine; by shadow's own `useradd` in the recommended one.
- Who owns the base is one value in the table, `base`: root by default, so nothing a user can write is run by root. Another number makes the base that user's to change, the door and its parts among it, and so hands that user what root runs at every entry.
- A folder's label decides what an app may do there: the base's data folders carry the label Android gives shared media, so an app the owner lists can be let in, and its program folders the label of system files, so every app can run a program there and none can write one.
- A plain restart keeps the labels. A system update that changes Android's rules for `/data` gives every file of the tree Android's own, and then only root could run a program there. `initrc` looks at one program's label before each start of dinit, 15 ms, and runs `setfiles` over the whole tree again when it is wrong; on the one phone tried, 588 files took a tenth of a second (2026-12-22).
- `touch /data/sysroot/.autorelabel` asks for the same by hand, as on Fedora, say after a change to `file_contexts`. It goes once a run ended well, so one cut off is made again.

## 4. Open

- Nothing in the layout today: the ssh door's folders come into the table with OpenSSH.
