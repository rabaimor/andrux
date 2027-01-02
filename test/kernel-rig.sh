#!/bin/bash
# kernel-rig.sh: what the kernel does for bionicbox, run for real on a Linux
# machine, never a phone: the door's way into init's view, its drop with the
# whole group list and its read-back, the home it makes; and sud, its start
# by ptrace and its stand-ins. The sandbox is a phone in miniature in a user
# namespace of its own, with a pid namespace whose process 1 stands for init
# a mount namespace whose tmpfs, nosuid as Android's /data, is the root, and
# a network namespace, where sud's abstract socket lives apart from the machine's.
# Inner numbers up to 65535 are real users there (/etc/subuid's block), so
# uid 2000 with groups 3003 and 1015 is a caller as on a phone.
#
# The program under test is a release in all but one thing, the Cargo feature
# kfault: run/sud/fault-<k> makes sud's k-th injected call one no kernel has,
# so the kernel itself fails it. It is built here, by bionicbox/build.sh, for
# test/kernel-rig.layout, whose ROOT is /tmp/kernel-rig/root; RIG_BIONICBOX
# names one built so elsewhere, as enter-mutants.sh does for each mutant. That
# build also reads the folders Android's init writes a restart into, and its
# word for one, under run/android, since no rig has Android's own.
#
# Its stock programs: test/sud-ids.c, built here by the NDK's clang, a setuid
# program that prints what the kernel gave it; and RIG_BUSYBOX, a static
# x86_64 busybox with su and passwd, its recipe's own configuration built with
# LAYOUT=test/kernel-rig.layout. Without it its cases fail as not run.
#
# From the environment, with no default: NDK and RUST_TOOLS, as
# bionicbox/build.sh reads them.
#
# Its cases are eight files beside it, sourced inside the sandbox:
# kernel-rig-sud.sh, sud and its stand-ins, 1 to 19; kernel-rig-door.sh, the
# door, 20 to 27, and the commands' names, 28; kernel-rig-tty.sh, the caller's
# terminal under sud, 29 to 50 and 57; kernel-rig-hold.sh, a start held at each
# step, sud's restart, stock su and login on a terminal, 51 to 56;
# kernel-rig-net.sh, the kernel's routing rules and dead addresses after af stop, 58 to 60, 70 and 83;
# kernel-rig-mem.sh, an owner's limit on the system's memory, 61 to 63;
# kernel-rig-restart.sh, a restart of the phone heard by initrc --phone-down, 64
# to 69, and initrc --check, 71;
# kernel-rig-mount.sh, the root's own mount made under a running system, 80.
# RIG_CASES="tty" runs those of one alone, hold only after tty.
# RIG_KERNEL=4.9, or another of test/old-kernel.c's, runs them all as on such a
# kernel, an older Android's: this machine's then answers as that one would.
#
# test/app-tty.c is no part of it: an app in miniature for a real phone, which
# has the one thing no sandbox does, Android's SELinux domains.
#
# Start it inside a scope that caps its tasks and memory:
#   RIG_BUSYBOX=/tmp/kernel-rig-bb/busybox systemd-run --user --scope -q -p Delegate=yes -p TasksMax=300 -p MemoryMax=1G timeout 600 bash test/kernel-rig.sh
# Delegate=yes hands the scope's groups to the rig: without it systemd ends the
# whole scope once the kernel ends one process of it for memory, as 62 asks.
set -u
PATH=/usr/bin
export PATH
HERE=$(cd "$(dirname "$0")/.." && pwd -P)
S=/tmp/kernel-rig
R=$S/root

if [ "${1-}" != --inside ]; then
	CLANG=${NDK:-}/toolchains/llvm/prebuilt/linux-x86_64/bin/clang
	[ -x "$CLANG" ] || { echo "set NDK, the NDK r30's folder; nothing ran"; exit 2; }
	case $(cat /proc/self/cgroup) in
	*run-*.scope*) ;;
	*) echo "not inside a systemd scope with a task cap: start it by the line in this file's head; nothing ran"; exit 2 ;;
	esac
	if [ -e "$S/lock" ] && kill -0 "$(cat "$S/lock")" 2>/dev/null; then echo "another kernel rig runs, pid $(cat "$S/lock"): nothing ran"; exit 2; fi
	mkdir -p "$S/root" "$S/out" && echo $$ > "$S/lock" || exit 2
	if [ -n "${RIG_BIONICBOX:-}" ]; then
		# a build made elsewhere, as enter-mutants.sh hands one: kfault, this layout
		mkdir -p "$S/out/x86_64-linux-android" && cp "$RIG_BIONICBOX" "$S/out/x86_64-linux-android/bionicbox" &&
			cp "$RIG_BIONICBOX.links" "$S/out/x86_64-linux-android/bionicbox.links" || exit 2
	else
		echo "building bionicbox, feature kfault, for $HERE/test/kernel-rig.layout"
		LAYOUT=$HERE/test/kernel-rig.layout OUT=$S/out CARGO_TARGET_DIR=$S/target sh "$HERE/bionicbox/build.sh" --kfault x86_64-linux-android > "$S/build.log" 2>&1 \
			|| { tail -20 "$S/build.log"; echo "the build failed: nothing ran"; exit 2; }
	fi
	# static as the base's programs, and like them with the compat library's
	# file for a kernel before 4.14
	for p in sud-ids sud-tty; do
		"$CLANG" --target=x86_64-linux-android24 -static -O2 -DBIONIC_COMPAT_STATIC -DBIONIC_COMPAT_SYSCONFDIR='""' -Wl,--wrap=madvise,--wrap=renameat2 \
			-o "$S/out/$p" "$HERE/test/$p.c" "${COMPAT_SRC:-$HERE/libbionic-compat}/kernel.c" || { echo "$p.c did not build: nothing ran"; exit 2; }
	done
	bb=${RIG_BUSYBOX:-}
	if [ -n "$bb" ] && ! grep -aq "$R/etc/shadow" "$bb"; then echo "RIG_BUSYBOX, $bb, names no $R/etc/shadow: built for another root; nothing ran"; exit 2; fi
	cp "$HERE/test/sud-client.py" "$HERE"/test/tty*.py "$S/out/"
	[ -z "${RIG_KERNEL:=}" ] || "$CLANG" --target=x86_64-linux-android24 -static -O2 -o "$S/out/old-kernel" "$HERE/test/old-kernel.c" \
		|| { echo "old-kernel.c did not build: nothing ran"; exit 2; }
	# the memory cases' tree is this scope: its processes into one group under it
	cg=/sys/fs/cgroup$(sed -n 's/^0:://p' /proc/self/cgroup); cg=${cg%/rig-own}
	[ "$(systemctl --user show -p Delegate --value "${cg##*/}")" = yes ] || { echo "the scope is not delegated: start it by the line in this file's head; nothing ran"; rm -f "$S/lock"; exit 2; }
	mkdir -p "$cg/rig-own" || exit 2
	for p in $(cat "$cg/cgroup.procs"); do echo "$p" > "$cg/rig-own/cgroup.procs"; done 2>/dev/null
	# every signal's handling the default inside, whatever the rig was started
	# under: nohup's ignored hangup would hide a guard against one
	unshare --user --map-root-user --map-auto --setgroups allow --pid --fork --mount-proc --mount --net \
		env -i --default-signal PATH=/usr/bin RIG_BUSYBOX="$bb" RIG_CG="$cg" RIG_CASES="${RIG_CASES:-sud door tty hold net mem restart mount}" \
		RIG_KERNEL="$RIG_KERNEL" ${RIG_KERNEL:+"$S/out/old-kernel" "$RIG_KERNEL"} bash "$0" --inside
	rc=$?
	rm -f "$S/lock"
	exit $rc
fi

# ---------------------------------------------------------------- inside
pass=0
fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; [ -n "${2-}" ] && printf '%s\n' "$2" | sed 's/^/     /'; }
check() { # check NAME COND-TEXT, by the exit of the command after
	local n=$1; shift
	if "$@"; then ok "$n"; else bad "$n" "$(cat "$S/o" 2>/dev/null; echo "rc=$rc")"; fi
}
has() { grep -qF -- "$1" "$S/o"; }
hasnt() { ! grep -qF -- "$1" "$S/o"; }

mount -t tmpfs -o mode=755,nosuid,nodev tmpfs "$R" || { echo "no tmpfs on $R"; exit 2; }
mkdir -p "$R/usr/bin" "$R/usr/lib/sud" "$R/usr/lib/test" "$R/run" "$R/etc" "$R/tmp" "$R/root" "$R/home" "$S/w"
chmod 1777 "$R/tmp"; chmod 755 "$S/w"
cp "$S/out/x86_64-linux-android/bionicbox" "$R/usr/bin/bionicbox"
ln -s bionicbox "$R/usr/bin/sud"
# the stand-ins, in sud's folder; the programs they stand for are in the bin
for n in su passwd; do ln -s ../../bin/bionicbox "$R/usr/lib/sud/$n"; done
cp "$S/out/sud-ids" "$R/usr/lib/test/ids"
# the users: sys taken, in inet and media_rw, its home made by the door's
# first entry; guest a line alone; an app has no line
printf 'root:x:0:0:root:%s/root:%s/usr/bin/sh\nsys:x:3:3::%s/home/sys:%s/usr/bin/sh\nguest:x:4:4::%s/home/guest:%s/usr/bin/sh\n' "$R" "$R" "$R" "$R" "$R" "$R" > "$R/etc/passwd"
printf 'root:x:0:\nsys:x:3:\nmedia_rw:x:1023:sys\ninet:x:3003:sys\n' > "$R/etc/group"
# the door: its link, the base's table for a home's mode, a skel, and a
# plain copy of sud-ids as the shell it starts
mkdir -p "$R/usr/lib/base" "$R/etc/skel/.config"
cp "$HERE/tree/usr/lib/base/layout" "$R/usr/lib/base/layout"
ln -s bionicbox "$R/usr/bin/enter"
cp "$S/out/sud-ids" "$R/usr/bin/ids-sh"
echo 'a skel file' > "$R/etc/skel/.profile"
if [ -n "$RIG_BUSYBOX" ]; then
	cp "$RIG_BUSYBOX" "$R/usr/bin/busybox"
	# as busybox-suid has them, a second one for su, passwd and login
	cp "$RIG_BUSYBOX" "$R/usr/bin/busybox.suid"
	chmod 755 "$R/usr/bin/busybox"; chmod 4755 "$R/usr/bin/busybox.suid"
	for n in sh id; do ln -s busybox "$R/usr/bin/$n"; done
	h0=$("$R/usr/bin/busybox" cryptpw rootpw) h3=$("$R/usr/bin/busybox" cryptpw syspw)
	printf 'root:%s:20000:0:99999:7:::\nsys:%s:20000:0:99999:7:::\n' "$h0" "$h3" > "$R/etc/shadow"
	chmod 600 "$R/etc/shadow"
fi
# the program of the name su, for the cases that ask sud for it
target() { # target MODE [OWNER:GROUP] [FILE]
	local f=${3:-$R/usr/lib/test/ids}
	chown "${2:-0:0}" "$f" && chmod "$1" "$f" && ln -sfn "$(realpath --relative-to="$R/usr/bin" "$f")" "$R/usr/bin/su"
}
# every call bounded: a start that hangs fails its case, never the rig
as2000() { timeout -s KILL 20 setpriv --reuid 2000 --regid 2000 --groups 3003,1015 "$@"; }
# the program sud started, by its command line: its name is su, as the
# stand-in's, but its first word is su, the stand-in's its full path
started() { pgrep -f -x "su${1:+ $1}"; }
sudlog() { cat "$S/sud.err"; }

# sud's abstract socket, by its name in the kernel's list
listening() { grep -q " @$R/run/sud/socket\$" /proc/net/unix; }
# sud started as dinit would, with a variable of its own that no program may
# see, and every signal's handling the default: a shell's own background job
# has Ctrl+C and Ctrl+\ ignored, which would hide sud's guard against them
startsud() {
	env -i --default-signal PATH=/usr/bin SUD_OWN=dinit "$R/usr/bin/sud" 2>> "$S/sud.err" &
	sudpid=$!
	for _ in $(seq 50); do listening && break; sleep 0.1; done
}
: > "$S/sud.err"
mkdir -p "$R/run/sud"
startsud
listening || { bad "sud listens" "$(sudlog)"; exit 1; }
ok "sud listens on @$R/run/sud/socket"
cd "$S/w" || exit 2

# the cases, by topic
for f in $RIG_CASES; do . "$HERE/test/kernel-rig-$f.sh"; done

kill "$sudpid" 2>/dev/null
echo "sud's own lines:"; sed 's/^/  /' "$S/sud.err"
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
