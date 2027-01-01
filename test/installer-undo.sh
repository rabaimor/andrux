#!/bin/bash
# installer-undo.sh: the installer's way back with some thousand files of
# packages in the tree, installer/install-undo.sh.in with install-steps.sh.in,
# on a Linux machine, never a phone: the two parts as they are, under mksh,
# Android's own sh, on a tree of 8,000 files in /tmp, with a stand-in for apk
# that takes away what its database lists. What it guards: the time, since a
# list of thousands cut by a pattern in sh takes minutes; and that all of it
# goes, or nothing where a file of the owner's is in it. Nothing is root.
#   RIG_BUSYBOX=<a static busybox> bash test/installer-undo.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd -P)
[ -x /usr/bin/mksh ] && [ -x "${RIG_BUSYBOX:-}" ] || { echo "it needs /usr/bin/mksh and RIG_BUSYBOX: nothing ran"; exit 2; }
RIG=$(mktemp -d /tmp/installer-undo.XXXXXX) || exit 2
trap 'rm -rf "$RIG"' EXIT
R=$RIG/root most=${MOST:-40} pass=0 fail=0
want() { local w=$1; shift; if "$@"; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $w"; tail -n 12 "$RIG/o" | cut -c1-200 | sed 's/^/     /'; fi; }
has() { grep -qF -- "$1" "$RIG/o"; }
part() { sed '1,/^$/d' "$here/installer/$1" | sed 's|/system/bin/|/usr/bin/|g; s|/usr/bin/sh|/usr/bin/mksh|g; s|@LIBDIR@|usr/lib|g; s|@SYSCONFDIR@|etc|g; s|@S*BINDIR@|usr/bin|g; s|@BINS@|*/usr/bin|g; s|@RUNSTATEDIR@|run|g; s|@TEMPDIR@|tmp|g'; }

# the tree as an install and a hundred packages leave it
tree() {
	rm -rf "$R" "$R.data" "$RIG/new"; mkdir -p "$R/usr/bin" "$R/usr/lib/apk/db" "$R/usr/share" "$R/etc/apk" "$R/root"
	cp "$RIG_BUSYBOX" "$R/usr/bin/busybox"
	printf '%s\n' '#!/bin/bash' "R=$R" 'case " $* " in *["<>="]*" del "*|*" del "*["<>="]*) echo "ERROR: No such package"; exit 1 ;; *" del "*)' \
		'awk '"'"'/^F:/ { d = substr($0, 3); if (d != "") ds[++n] = d } /^R:/ { print "f " d "/" substr($0, 3) } END { for (i = n; i; i--) print "d " ds[i] }'"'"' "$R/usr/lib/apk/db/installed" > "$R.del"' \
		'cd "$R" && sed -n "s/^f //p" "$R.del" | xargs rm -f; sed -n "s/^d //p" "$R.del" | xargs rmdir --ignore-fail-on-non-empty; rm "$R.del"; echo "a script of a package speaks" ;; esac' > "$R/usr/bin/apk"
	chmod 755 "$R/usr/bin/apk"
	{ printf 'F:usr/bin\nR:apk\nR:busybox\n'
	for d in $(seq 100); do echo "F:usr/share/p$d"; for f in $(seq 80); do echo "R:file$f"; done; done; } > "$R/usr/lib/apk/db/installed"
	(cd "$R/usr/share" && for d in $(seq 100); do mkdir p$d; done && seq 100 | while read -r d; do seq -f "p$d/file%g" 80; done | xargs touch)
	for a in $("$RIG_BUSYBOX" --list); do [ -e "$R/usr/bin/$a" ] || ln -s "$R/usr/bin/busybox" "$R/usr/bin/$a"; done
	ln -sfn "$R/usr/bin/busybox.suid" "$R/usr/bin/su"
	for f in passwd group shadow machine-id shells; do echo "$f" > "$R/etc/$f"; done; printf '%s\n' base 'byfile><Q1iYCcQ7=' 'pinned=1.2-r0' > "$R/etc/apk/world"
}
{
	printf '%s\n' "NL='" "'" 'put() { print -r -- "$1"; }' 'putn() { print -rn -- "$1"; }' 'say() { put "$*"; }' \
		"self=install again=install BASE=base R=$R KEEP=$R.data BB=$RIG_BUSYBOX n=0 over= caps= eof=0 done_u= back_cmd= back_want= mode=run undo=1 renew=\${RENEW-}"
	part install-steps.sh.in; part install-undo.sh.in
	# the undo lines in the installer's own forms, the last step's first
	printf '%s\n' "all_u=\$(cat $RIG/undo)\$NL" 'if [ "$renew" = keep ]; then keepout; else undoall; fi'
} | sed "s|/data/local/tmp/|$RIG/|g" > "$RIG/run"
gone() { printf '%s\n' "[ ! -d $1 ] || rmdir $1"; }
{
	printf '%s\n' "[ ! -x $R/usr/bin/apk ] || $R/usr/bin/apk --repositories-file /dev/null --quiet del \$(sed \"s/[@<>=~].*//\" $R/etc/apk/world)" "rm -f $R/etc/shells" \
		"[ ! -d $R/usr/bin ] || ls -l $R/usr/bin | $RIG_BUSYBOX awk '\$(NF - 1) == \"->\" && \$NF == \"$R/usr/bin/busybox\" || \$NF == \"$R/usr/bin/busybox.suid\" { print \"$R/usr/bin/\" \$(NF - 2) }' | $RIG_BUSYBOX xargs -r rm"
	gone "$R/usr/bin"; for f in passwd group shadow machine-id apk/world; do echo "rm -f $R/etc/$f"; done; gone "$R/etc/apk"; gone "$R/etc"
	echo "rm -f $R/usr/lib/apk/db/installed"; for d in usr/lib/apk/db usr/lib/apk usr/lib usr/share usr root; do gone "$R/$d"; done
	echo -; echo "$RIG_BUSYBOX mv -n -T $R $RIG/new"; echo "rmdir $RIG/new"
} > "$RIG/undo"
go() { SECONDS=0; echo y | env "$@" timeout -s KILL "$most" /usr/bin/mksh "$RIG/run" > "$RIG/o" 2>&1; rc=$?; took=$SECONDS; }

tree; go RENEW=
want "the way back with 8,000 files of packages: whole within $most s, took $took" [ "$rc" = 0 ]
want "said" has "nothing this installer makes is left"
want "nothing of it there" [ ! -e "$R" ]
tree; echo mine > "$R/root/note"; go RENEW=
want "a file of the owner's in it: refused within $most s, took $took" [ "$rc" = 1 ]
want "that one file named, and the way on" eval 'has "$R/root/note" && has "[-] 1 of the" && has "--undo --keep"'
want "nothing taken" [ "$(find "$R/usr/share" -type f | wc -l)" = 8000 ]
go RENEW=keep
want "--keep: whole within $most s, took $took" [ "$rc" = 0 ]
want "the owner's file and the system's id aside, the tree gone" eval '[ "$(cat "$R.data/tree/root/note")" = mine ] && [ -f "$R.data/tree/etc/machine-id" ] && [ ! -e "$R" ]'
want "a package put in from its file, or at a version, by its name alone" [ "$(tr '\n' ' ' < "$R.data/identity/packages")" = "byfile pinned " ]
want "no file of a package's with them" [ "$(find "$R.data/tree" -type f | wc -l)" = 2 ]
echo "installer-undo: $pass passed, $fail failed, $(date '+%F %T')"
[ "$fail" = 0 ]
