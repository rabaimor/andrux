#!/bin/bash
# old-kernel.sh: static programs on a kernel of an older Android, on a Linux
# machine of x86_64, no phone and nothing root: test/old-kernel.c makes this
# machine's kernel answer as an older one would. Three parts:
#   1. the compat library's kernel.c: a program linked as the base's are runs
#      on every kernel, its child draws random numbers of its own, and it
#      renames a file
#   2. its mutants, each caught: no wrap at all; one that says yes to libc.a
#      and empties nothing in the child; and renames as libc.a has them
#   3. each command given: it ends on every kernel as on this machine's own
#   NDK=<the NDK r30's prebuilt/linux-x86_64> bash test/old-kernel.sh ["PROGRAM ARGUMENT..."]...
# as with the base's four: "busybox true" "apk --version" "dinit --version"
# "initrc --help", each by its path. COMPAT_SRC, the compat library's sources, is
# ../libbionic-compat unless named.
set -u
here=$(cd "$(dirname "$0")" && pwd -P)
CC="${NDK:?the NDK r30, its folder prebuilt/linux-x86_64}/bin/clang --no-default-config --target=x86_64-linux-android24 -static -O2 -Wall -Werror"
SRC=${COMPAT_SRC:-$here/../libbionic-compat}
T=$(mktemp -d /tmp/old-kernel.XXXXXX) || exit 2
trap 'rm -rf "$T"' EXIT
pass=0; fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL $*"; }
KERNELS="3.10 3.18 4.4 4.9 4.14 4.19 5.4"
$CC -o "$T/old-kernel" "$here/old-kernel.c" || exit 2
W=-Wl,--wrap=madvise
# built NAME KERNEL.C [FLAG]...: the calls' program with that file of the library
built() {
	local n=$1 k=$2; shift 2
	$CC -DBIONIC_COMPAT_STATIC -DBIONIC_COMPAT_SYSCONFDIR='"/etc"' -I"$SRC" -c -o "$T/$n.o" "$k" &&
		$CC -o "$T/$n" "$here/old-kernel-calls.c" "$T/$n.o" "$@"
}
built whole "$SRC/kernel.c" $W,--wrap=renameat2 || { echo "kernel.c does not build"; exit 2; }
for k in $KERNELS; do
	o=$(timeout 20 "$T/old-kernel" $k "$T/whole" 2>&1) && [ -z "$o" ] && ok || bad "$k: ended $?, $o"
done
"$T/whole" && ok || bad "this machine's own kernel"

# the mutants, on the kernels before 4.14
$CC -o "$T/none" "$here/old-kernel-calls.c" || exit 2
sed 's/^\t\tpthread_atfork(0, 0, wipe);$/\t\t(void)wipe;/' "$SRC/kernel.c" > "$T/yes.c"
cmp -s "$SRC/kernel.c" "$T/yes.c" && { echo "the mutant changed nothing in kernel.c"; exit 2; }
built yes "$T/yes.c" $W,--wrap=renameat2 && built plain "$SRC/kernel.c" $W || exit 2
o=$(timeout 20 "$T/old-kernel" 3.10 "$T/plain" 2>&1); case $o in "rename: Function not implemented") ok ;; *) bad "3.10: libc.a's own renames are not caught: $o" ;; esac
for k in 3.10 3.18 4.4 4.9; do
	o=$(timeout 20 "$T/old-kernel" $k "$T/none" 2>&1); case $o in *MADV_WIPEONFORK*) ok ;; *) bad "$k: with no wrap libc.a should end the program, and it says: $o" ;; esac
	o=$(timeout 20 "$T/old-kernel" $k "$T/yes" 2>&1); case $o in *"the same numbers"*) ok ;; *) bad "$k: the mutant that empties nothing is not caught: $o" ;; esac
done

for c; do
	want=$(eval "$c" 2>&1; echo "ended $?")
	for k in $KERNELS; do
		o=$(eval "timeout 20 $T/old-kernel $k $c" 2>&1; echo "ended $?")
		[ "$o" = "$want" ] && ok || bad "$k: $c: $o"
	done
done
echo "old-kernel: $pass passed, $fail failed, $(date '+%F %T')"
[ "$fail" = 0 ]
