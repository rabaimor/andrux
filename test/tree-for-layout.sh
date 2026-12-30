#!/bin/bash
# tree-for-layout.sh: tree-for-layout.py tried: by the default layout tree/
# byte for byte; by one with every folder renamed and some inside others,
# no default name left, and base-layout there takes its table and makes each
# folder ahead of what is in it. Writes under /tmp alone.
#   bash test/tree-for-layout.sh
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd -P)
T=$(mktemp -d /tmp/tree-for-layout.XXXXXX)
fail=0
want() { local what=$1; shift; "$@" || { fail=1; echo "FAIL: $what"; }; }
none() { ! grep "$@"; }
printf '%s\n' ROOT=/data/other/n OWNER=0 PREFIX=sys BINDIR=programs SBINDIR=programs/root LIBDIR=libs LIBEXECDIR=libs/exec \
	DATADIR=sys/data LOCALDIR=mine SYSCONFDIR=settings LOCALSTATEDIR=state RUNSTATEDIR=state/run TEMPDIR=state/temp > "$T/names"
# usr kept, its folders not: each usual name still a link, usr's too
sed -e 's/^BINDIR=.*/BINDIR=programs/; s/^SBINDIR=.*/SBINDIR=programs/' "$HERE/default.layout" > "$T/half"
for l in "$HERE/default.layout" "$T/names" "$T/half"; do
	want "written by $l" python3 -I "$HERE/tree-for-layout.py" "$l" "$T/out-$(basename "$l")"
done
D=$T/out-default.layout N=$T/out-names H=$T/out-half
(cd "$HERE/tree" && find . -type f | sort) > "$T/files"
want "the default's files" cmp -s "$T/files" <(cd "$D" && find . -type f | sort)
while read -r f; do want "$f as in tree/" cmp -s "$HERE/tree/$f" "$D/$f"; done < "$T/files"
want "no default name left" none -rnE '(^|[^A-Za-z0-9_.-])(usr|etc|var|tmp)/|/data/sysroot' "$N"
sed -i 's|^PATH=/system/bin|PATH=/usr/bin|' "$N/programs/base-layout" "$H/programs/base-layout"
for t in "$N" "$H"; do
	want "its table taken" sh "$t/programs/base-layout" lines --root /data/other/n > "$T/lines"
	want "each folder ahead of what is in it" awk '$1=="mkdir"{made[$2]=1} {p=$NF; sub(/\/[^\/]*$/,"",p); if (p!="/data/other" && !(p in made)) {print "not yet made: " p; bad=1}} END{exit bad}' "$T/lines"
	want "each folder once" test -z "$(grep ^mkdir "$T/lines" | sort | uniq -d)"
done
want "nologin beside root's other tools" grep -q 'us=.*/programs/root/nologin;' "$N/libs/base/users"
want "a link inside usr" grep -qE '^usr/bin +l .* \.\./programs$' "$H/usr/lib/base/layout"
rm -r "$T"
[ "$fail" = 0 ] && echo "tree-for-layout: all as wanted"
exit "$fail"
