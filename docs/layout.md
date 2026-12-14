# Layout

The tree under `/data/andrux`; started 2026-11-26, merged into `usr` on 2026-11-27.

## 1. The tree

```text
/data/andrux/
  bin -> usr/bin    sbin -> usr/sbin    lib -> usr/lib     three links
  usr/bin/    what any user runs
  usr/sbin/   what needs uid 2000 or more: the door, andrux, among it
  usr/lib/    libraries; usr/lib/andrux/ holds the door's own parts
  usr/share/  usr/include/   the packages' own
  usr/local/  what someone builds by hand, outside the package manager
  etc/        configuration
  etc/passwd  etc/group   the users and their groups, in Linux's own formats,
                          written at install from Android's own ids
  etc/andrux/env/     one file per exported variable
  etc/andrux/conf/    one file per looked-up value
  etc/skel/           the template of a new home
  var/      state, logs, the package database
  run/      sockets and pid files, a RAM folder mounted by initrc at each boot
  tmp/      open to every user, sticky, a RAM folder mounted by initrc at each boot
  root/     root's home
  home/     every other user's home, made on its first entry
  sysroot/  the tree of an optional overlay of the system partition; not the
            base's, and nothing makes it yet
```

## 2. Why each part is where it is

- `/data` is where root solutions keep their own trees, `/data/adb`.
- Every program is compiled with these folders from the system's layout file, `default.layout` for this tree, as Linux's packages carry `/usr` and `/etc`; another root is a rebuild from that system's own layout file, and the installer can't choose another root yet.
- The layout is the merged one of today's Linux: `bin`, `sbin` and `lib` are links into `usr`, and `usr/sbin` stays apart from `usr/bin`, as Debian and Fedora have it.
- Which files are andrux's own and which a package's is the package manager's record, not a folder.
- The door, `usr/sbin/enter`, also reached as `sbin/enter`, is run only by root, from any root shell, so every way in works the same.
- Base programs stand without the packages' libraries, so a package upgrade can never break the way in: with `lib` a link to `usr/lib`, no folder could keep the two apart.
- `usr/sbin` holds only what needs uid 2000 or more: no package of Termux's needs root, so only andrux's own Android tools land there, scanmem among them.

## 3. One table for every path

- Every path of the base stands in one table with its kind, owner, group, mode and label: `tree/usr/lib/andrux/layout`.
- `sysroot/` is no path of the base: no line of the table names it and nothing of andrux makes it, so it will keep the owner of whoever makes it.
- What makes a path sets each of the four by a line of its own and reads it back against the table. Nothing is left to a default: on one phone a root shell made a new folder 700 and on another 755, a new file takes its folder's label, and a renamed one keeps its own, each measured.
- `usr/sbin/andrux-layout` puts the table to work: `lines` prints every line that makes a tree as the table has it, `undo` the lines that take it away again, `read` the lines that read one back, `expect` what those must print, and `check` reads a tree back itself and names each difference. None of its words writes.
- `usr/sbin/andrux-put SRC PLACE` puts one file of values into its place, as root: a file one deep in a folder whose table line is `FOLDER/*` of kind `v`, today `etc/andrux/conf/` and its `limits/`, and `etc/andrux/env/`. It writes a copy beside the place under a dot-first name no reader takes, gives it the table's owner, mode and label, renames it in and reads it back; an identical file is left alone. It never writes one of andrux's own paths, never makes or mends a folder, never writes through a link, and checks no value, which each reader checks. `--guide` shows its lines and runs none. Listing it for a user, in a list such as `csu`'s, hands that user root, since the door reads `PATH`'s folders and every user's shell in `etc/andrux/conf/`, and root's sessions take `etc/andrux/env/`.
- `etc/passwd` and `etc/group` are written, not shipped: the installer's two lines for each run `andrux-layout passwd` or `group` on the phone, so the ids are that phone's own, and put the file in place only when none is there; from then on it is the system's, as on Linux. The door adds a user's lines with its home, under the lock shadow's own tools take, so `etc/passwd` lists the users that have homes.
- Who owns the base is one value in the table, `base`: root by default, so nothing a user can write is run by root. Another number makes the base that user's to change, the door and its parts among it, and so hands that user what root runs at every entry.
- A folder's label decides what an app may do there: the base's data folders carry the label Android gives shared media, so an app the owner lists can be let in, and its program folders the label of system files, so every app can run a program there and none can write one.
- A plain restart keeps the labels; a system update that changes Android's rules for `/data` relabels the tree, and andrux's boot then sets them again from the same table.

## 4. Open

- Nothing in the layout today: the ssh door's folders come into the table with OpenSSH.
