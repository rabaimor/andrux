#!/bin/sh
# compat-calls.sh OUT TREE LEVEL...: the compat library's calls tried on
# plain Android, with no phone: compat-calls.c, dynamic and static, and a
# program that takes the address of every call of calls.tsv a header
# declares, so none is missing from a header, the library or the archive;
# each run on every LEVEL in the rig of andrux-aports, rigs/bionic/room.sh.
#
# From the environment: CC, the packages' clang, whose config links the
# library; COMPAT_SRC, the library's sources; STATIC, the folder of its
# static archive and wrap.flags; RIG, the rig's room.sh, with what it reads
# (IMAGES, QEMU, LAYOUT); BIN, the tree's bin. TREE is a system's folder with
# busybox. It ends with 1 when one call failed.
set -eu
[ $# -ge 3 ] || { echo "usage: CC= COMPAT_SRC= STATIC= RIG= BIN= compat-calls.sh OUT TREE LEVEL..." >&2; exit 2; }
out=$1 tree=$2; shift 2
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
t=$COMPAT_SRC/calls.tsv
{
	echo '#define _GNU_SOURCE'
	awk -F '\t' '!/^#/ && NF && $2 != "-" { print "#include <" $2 ">" }' "$t" | sort -u
	echo 'void *volatile all[] = {'
	awk -F '\t' '!/^#/ && NF && $2 != "-" { print "(void *)&" $1 "," }' "$t"
	echo '}; int main(void) { for (unsigned i = 0; i < sizeof all / sizeof *all; i++) if (!all[i]) return 1; return printf("%zu names\n", sizeof all / sizeof *all) < 0; }'
} > "$out/names.c"
wrap=$(cat "$STATIC/wrap.flags")
# NAME SOURCE...: one test program, dynamic and static
build() {
	n=$1; shift
	$CC -DBIN="\"$BIN\"" -Wno-deprecated-declarations -Wno-unused-result "$@" -o "$out/$n" -lm
	$CC -static -DBIN="\"$BIN\"" -Wno-deprecated-declarations -Wno-unused-result "$@" $wrap -L"$STATIC" -o "$out/$n.static" -lm -ldl
}
build compat-calls "$here"/compat-calls*.c
build names "$out/names.c"
rc=0
for level; do
	for p in names names.static compat-calls compat-calls.static; do
		echo "$level $p: $(BINDS="$out:/t" sh "$RIG" "$level" "$tree" "/t/$p" 2>&1 | tail -n 40)"
	done
done | tee "$out/result"
! grep -qE 'FAIL|[1-9][0-9]* failed|Abort|fault|WARNING|CANNOT|not found' "$out/result" || rc=1
exit $rc
