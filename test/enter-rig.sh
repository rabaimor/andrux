#!/bin/bash
# enter-rig.sh: the logic of the door, enter, and the boot entry, initrc, on a
# Linux machine, never a phone: bionicbox's rig build (the Cargo feature rig)
# in a copy of tree/ under /tmp, every /system/bin and /proc of its a scratch
# folder of stand-ins. Nothing here is root and nothing mounts: each act is
# a line in the rig's log, as the stand-ins of the shell door's time wrote
# them, and a fault is a file the build reads. What the kernel does with
# those acts is test/kernel-rig.sh's.
#
# The program: RIG_BIONICBOX, a rig build made by
#   OUT=/tmp/bionicbox-out-rig sh bionicbox/build.sh --rig x86_64-linux-android
# or, without it, one the rig builds itself first.
#
# The stand-ins run under the base's busybox, $R/usr/bin/busybox here a
# stand-in that hands each applet to the stand-in of its name. Inside a
# stand-in only shell builtins and full paths: a stand-in that names a tool
# bare, with the stand-ins first in PATH, starts itself without end. So the
# rig refuses to run outside a scope that caps its tasks and memory:
#   systemd-run --user --scope -q -p TasksMax=300 -p MemoryMax=1G timeout 600 bash test/enter-rig.sh
# One case alone: add its number, as  bash test/enter-rig.sh 2
# Its cases are eleven files beside it, by topic, sourced after the harness
# below: enter-rig-door.sh, -boot.sh, -ram.sh, -users.sh, -env.sh, -group.sh,
# -android.sh, -net.sh, -solo.sh, -storage.sh and -kept.sh.
# The stand-ins' shell: RIG_SH, its full path, as
#   RIG_SH=$HOME/tmp/andrux-switch/bin/ash bash test/enter-rig.sh
# The rig reads it once and writes the path into the stand-ins' text.
#
# Retired with the shell door on 2026-12-16: case 2, its internal word typed
# by hand, and 27, initrc's; the parts of 12 and 41 about starting again.
set -u
PATH=/usr/bin
export PATH
case $(/usr/bin/cat /proc/self/cgroup) in
*run-*.scope*) ;;
*) echo "not inside a systemd scope with a task cap: start it by the line in this file's head; nothing ran"; exit 2 ;;
esac
ulimit -u $(( $(/usr/bin/ps -L -u "$(/usr/bin/id -u)" --no-headers | /usr/bin/wc -l) + 300 ))
HERE=$(cd "$(/usr/bin/dirname "$0")/.." && pwd -P)
TREE=${RIG_TREE:-$HERE/tree}
RIG=/tmp/enter-rig.$$
only=${1:-all}
SH_FORM=${RIG_SH:-/bin/bash}
case $SH_FORM in
/*[!A-Za-z0-9._/-]*|[!/]*) echo "RIG_SH takes a full path of plain characters, and '$SH_FORM' is none: nothing ran"; exit 2 ;;
esac
[ -f "$SH_FORM" ] && [ -x "$SH_FORM" ] || { echo "the rig's shell, $SH_FORM, is not there or can't be run: nothing ran"; exit 2; }
if [ -z "${RIG_BIONICBOX:-}" ]; then
	echo "building bionicbox's rig build"
	OUT=/tmp/enter-rig-build.$$ /bin/sh "$HERE/bionicbox/build.sh" --rig x86_64-linux-android > /tmp/enter-rig-build.$$.log 2>&1 \
		|| { /usr/bin/tail -20 /tmp/enter-rig-build.$$.log; echo "the build failed: nothing ran"; exit 2; }
	RIG_BIONICBOX=/tmp/enter-rig-build.$$/x86_64-linux-android/bionicbox
fi
pass=0
fail=0
INIT='mnt:[4026531841]'
APPV='mnt:[4026535898]'
NEWV='mnt:[4026536000]'

ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL case $case_n: $*"; }
want() { # want <what> <condition...>
	local what=$1; shift
	if "$@"; then ok; else bad "$what"; fi
}
has() { /usr/bin/grep -qF -- "$2" "$1"; }
hasnt() { ! /usr/bin/grep -qF -- "$2" "$1"; }
lines() { /usr/bin/grep -cF -- "$2" "$1"; }
# A umask by its value, not its form: bash prints 0022, mksh 022.
umask_is() { [ -n "$1" ] && [ $((8#$1)) = $((8#$2)) ]; }

standin() { # standin <name> <body>
	printf '%s\n' '#!/bin/bash' 'RIG=${0%/bin/*}' "$2" > "$RIG/bin/$1"
	/usr/bin/chmod 755 "$RIG/bin/$1"
}

fresh() {
	case $RIG in /tmp/enter-rig.[0-9]*) ;; *) echo "the rig's folder has no name of its own: $RIG"; exit 2 ;; esac
	/usr/bin/rm -rf "$RIG"
	/usr/bin/mkdir -p "$RIG/bin" "$RIG/proc/self/ns" "$RIG/proc/1/ns" "$RIG/views" "$RIG/t" "$RIG/tu/projects" "$RIG/tu/res"
	/usr/bin/cp -R "$TREE" "$RIG/root"
	local f
	for f in usr/bin/base-layout; do
		/usr/bin/sed -i -e "s|^#!/data/sysroot/usr/bin/busybox sh|#!$RIG/root/usr/bin/busybox sh|" -e "s|/system/bin|$RIG/bin|g" -e "s|/proc/|$RIG/proc/|g" -e "s|/dev/shm|$RIG/dev/shm|g" "$RIG/root/$f"
	done
	# the base's busybox: each applet handed to the stand-in of its name
	printf '%s\n' '#!/bin/bash' "RIG=$RIG" 'a=$1; shift; exec "$RIG/bin/$a" "$@"' > "$RIG/root/usr/bin/busybox"
	/usr/bin/chmod 755 "$RIG/root/usr/bin/busybox"
	PROG=enter
	R=$RIG/root
	BBX=$R/usr/bin/busybox
	# the system as a phone would hold it
	/usr/bin/mkdir -p "$R/tmp" "$R/run" "$R/home/sys/projects" "$R/home/sys/res" "$R/home/sys/.config/environment.d" "$R/root" \
		"$R/etc/security" "$R/etc/skel"
	# its owner's lines: the shell here, a name handed on, and a user of their
	# own for enter alone, sys; case 15 is enter alone with no such line
	printf '%s\n' "shell $RIG/bin/fakeshell" 'pass MY_OWN_NAME' 'user sys' >> "$R/etc/enter.conf"
	# PAM's, systemd's and shadow's files, which the door no longer reads, as
	# Alpine's base has none: here so a case shows they are not read
	printf '%s\n' '# shadow' "ENV_SUPATH	PATH=$RIG/t/rootonly" "ENV_PATH	PATH=$RIG/t/files/usr/bin" 'UMASK 027' 'HOME_MODE 0750' > "$R/etc/login.defs"
	printf '%s\n' '# pam_env' 'LANG=en_US.UTF-8' 'FROM_PAM_ENV=1' > "$R/etc/environment"
	printf '%s\n' 'FROM_ENV_D=1' > "$R/home/sys/.config/environment.d/10-a.conf"
	printf '%s\n' 'skel file' > "$R/etc/skel/.profile"
	# the kernel's files
	printf 'Name:\tsh\nUid:\t0\t0\t0\t0\nGid:\t0\t0\t0\t0\n' > "$RIG/proc/self/status"
	printf '%s\n' '21 1 253:0 / / rw shared:1 - ext4 /dev/root rw' '22 21 0:5 / /data rw shared:46 - f2fs /dev/block/dm-48 rw' '23 21 0:6 / /proc rw - proc proc rw' > "$RIG/views/init.mountinfo"
	/usr/bin/sed 's/ shared:/ master:/' "$RIG/views/init.mountinfo" > "$RIG/views/app.mountinfo"
	/usr/bin/ln -s "$INIT" "$RIG/proc/1/ns/mnt"
	/usr/bin/ln -s / "$RIG/proc/1/root"
	# Android's variables as a Samsung phone's init had them in 2026-12: its own
	# environment, PATH and the boot stamps alone; the export lines of its files,
	# here two names of AOSP's list, one from the file load_exports names, and
	# what no session may take
	printf 'PATH=/product/bin:/system/bin\0FIRST_STAGE_STARTED_AT=1\0ANDROID_ROOT=/init-root\0' > "$RIG/proc/1/environ"
	/usr/bin/mkdir -p "$RIG/system/etc/init/hw" "$RIG/data/system/environ"
	printf '%s\n' 'on early-init' '    export ANDROID_ROOT /system' '    export HOME /' '    export TERM linux' '    export VENDOR_ONLY 1' \
		'    export LD_PRELOAD /evil.so' '    export ENTER_C evil' > "$RIG/init.environ.rc"
	printf '%s\n' 'on post-fs-data' '    load_exports /data/system/environ/classpath' > "$RIG/system/etc/init/hw/init.rc"
	echo 'export BOOTCLASSPATH /apex/a.jar:/apex/b.jar' > "$RIG/data/system/environ/classpath"
	echo -1000 > "$RIG/proc/self/oom_score_adj"
	/usr/bin/mkdir -p "$RIG/proc/sys/kernel/random" "$RIG/dev"
	echo 0a1b2c3d-4e5f-6789-abcd-ef0123456789 > "$RIG/proc/sys/kernel/random/uuid"
	echo localhost > "$RIG/proc/sys/kernel/hostname"
	: > "$RIG/log"
	: > "$RIG/mounts"
	# stand-ins: each writes its line, then does what a phone's would as far as a rig needs
	standin sh 'echo "'"$SH_FORM"' $*" >> "$RIG/shells"
exec '"$SH_FORM"' "$@"'
	standin nsenter 'echo "nsenter $*" >> "$RIG/log"
[ -z "${LD_LIBRARY_PATH:-}" ] || echo "LEAK into nsenter: LD_LIBRARY_PATH=$LD_LIBRARY_PATH" >> "$RIG/log"
[ "$1 $2" = "--mount=$RIG/proc/1/ns/mnt --" ] || { echo "nsenter stand-in: other words than --mount=/proc/1/ns/mnt --" >&2; exit 97; }
shift 2
if [ ! -e "$RIG/mutant-nsenter" ]; then
	/usr/bin/ln -sfn "$(/usr/bin/readlink "$RIG/proc/1/ns/mnt")" "$RIG/proc/self/ns/mnt"
	/usr/bin/cp "$RIG/views/init.mountinfo" "$RIG/proc/self/mountinfo"
	# the view of the parent of any process started from here on, where the rig made no entry for it
	/usr/bin/ln -sfn "$(/usr/bin/readlink "$RIG/proc/1/ns/mnt")" "$RIG/proc/caller-ns"
fi
exec "$@"'
	standin mount 'echo "mount $*" >> "$RIG/log"; [ ! -e "$RIG/fail-mount" ] || exit 1; echo "$*" >> "$RIG/mounts"; exit 0'
	standin umount 'echo "umount $*" >> "$RIG/log"; exit 0'
	standin env 'i=0; [ "${1-}" != "-i" ] || i=1
n=0; for a in "${@:$((i + 1))}"; do case $a in *=*) n=$((n + 1)) ;; *) break ;; esac; done
if [ "$i" = 1 ]; then echo "env -i <$n values> ${*:$((i + n + 1))}" >> "$RIG/log"; else echo "env <$n values> ${*:$((n + 1))}" >> "$RIG/log"; fi
exec /usr/bin/env "$@"'
	standin chpst 'echo "chpst $*" >> "$RIG/log"
[ "$1" = -u ] || { echo "chpst stand-in: no -u" >&2; exit 97; }
spec=$2
shift 2
case $spec in :*) ;; *) echo "chpst stand-in: -u without numbers" >&2; exit 97 ;; esac
# the drop as the kernel shows it, in the status file the door reads back:
# :uid:gid:groups..., the gid and each after it the groups; a mutant chpst
# keeps root, or adds a group of root'"'"'s, log, 1007
IFS=: read -r _ u g rest <<< "$spec"
gs="$g${rest:+ ${rest//:/ }}"
[ ! -e "$RIG/mutant-chpst-keeps-root" ] || { u=0; g=0; gs=0; }
[ ! -e "$RIG/mutant-chpst-adds-group" ] || gs="$gs 1007"
# one status file stands for every process here, so the one of the caller
# comes back once the program ends, as a real drop leaves it untouched
# a variable of its own, as any tool in the drop may set: the door must hand
# the session none of it
CHPST_OWN=1
export CHPST_OWN
/usr/bin/cp "$RIG/proc/self/status" "$RIG/proc/self/status.chpst.$$"
printf "Name:\tsh\nUid:\t%s\t%s\t%s\t%s\nGid:\t%s\t%s\t%s\t%s\nGroups:\t%s \n" "$u" "$u" "$u" "$u" "$g" "$g" "$g" "$g" "$gs" > "$RIG/proc/self/status"
"$@"
rc=$?
/usr/bin/mv "$RIG/proc/self/status.chpst.$$" "$RIG/proc/self/status"
exit $rc'
	standin id '[ -z "${LD_LIBRARY_PATH:-}" ] || echo "LEAK into id: LD_LIBRARY_PATH=$LD_LIBRARY_PATH" >> "$RIG/log"
case "$1 $2" in
"-u root") echo 0 ;; "-u bin") echo 2 ;; "-u sys") echo 3 ;; "-u system") echo 1000 ;; "-u shell") echo 2000 ;; "-u nobody") echo 9999 ;;
"-nu 0") echo root ;; "-nu 2") echo bin ;; "-nu 3") echo sys ;; "-nu 1000") echo system ;; "-nu 2000") echo shell ;; "-nu 9999") echo nobody ;;
"-g root") echo 0 ;; "-g bin") echo 2 ;; "-g sys") echo 3 ;; "-g system") echo 1000 ;; "-g shell") echo 2000 ;; "-g inet") echo 3003 ;; "-g nobody") echo 9999 ;;
"-gn root") echo root ;; "-gn bin") echo bin ;; "-gn sys") echo sys ;; "-gn system") echo system ;; "-gn shell") echo shell ;; "-gn inet") echo inet ;; "-gn nobody") echo nobody ;;
"-un ")
	u=; while read -r k v rest; do [ "$k" != Uid: ] || { u=$v; break; }; done < "$RIG/proc/self/status"
	case $u in 0) echo root ;; 2) echo bin ;; 3) echo sys ;; 1000) echo system ;; 2000) echo shell ;; 9999) echo nobody ;; *) echo "id: unknown ID $u" >&2; exit 1 ;; esac ;;
*) echo "id: no such user" >&2; exit 1 ;;
esac'
	standin readlink 'p=${@: -1}
case $p in "$RIG"/proc/[0-9]*/ns/mnt) if [ ! -L "$p" ] && [ -L "$RIG/proc/caller-ns" ]; then exec /usr/bin/readlink "$RIG/proc/caller-ns"; fi ;; esac
exec /usr/bin/readlink "$@"'
	standin grep 'exec /usr/bin/grep "$@"'
	standin stat 'exec /usr/bin/stat "$@"'
	# pidof as toybox's: each pid whose command line's first word, or its last
	# part, is one of the names, one line; 1 when none
	standin pidof 'echo "pidof $*" >> "$RIG/log"; [ ! -e "$RIG/fail-pidof" ] || exit 126; [ ! -e "$RIG/miss-pidof" ] || exit 1; [ ! -e "$RIG/wrong-pidof" ] || { echo 1; exit 0; }
out=
for p in "$RIG"/proc/[0-9]*; do
	a=; IFS= read -r -d "" a < "$p/cmdline" 2>/dev/null
	[ -n "$a" ] || continue
	for n in "$@"; do
		if [ "$a" = "$n" ] || [ "${a##*/}" = "$n" ]; then out="$out${out:+ }${p##*/}"; break; fi
	done
done
[ -n "$out" ] || exit 1
echo "$out"'
	standin mkdir 'echo "mkdir $*" >> "$RIG/log"; exec /usr/bin/mkdir "$@"'
	standin chmod 'echo "chmod $*" >> "$RIG/log"; exec /usr/bin/chmod "$@"'
	standin cp 'echo "cp $*" >> "$RIG/log"; exec /usr/bin/cp "$@"'
	standin chown 'echo "chown $*" >> "$RIG/log"; [ ! -e "$RIG/mutant-chown-fails" ] || exit 1
exit 0'
	standin rmdir 'echo "rmdir $*" >> "$RIG/log"; exec /usr/bin/rmdir "$@"'
	standin setfattr 'echo "setfattr $*" >> "$RIG/log"; [ ! -e "$RIG/fail-setfattr" ] || exit 1; exit 0'
	standin cat 'exec /usr/bin/cat "$@"'
	standin setsid 'echo "setsid $*" >> "$RIG/log"; exec "$@"'
	standin ln 'echo "ln $*" >> "$RIG/log"; exec /usr/bin/ln "$@"'
	standin mv 'echo "mv $*" >> "$RIG/log"; exec /usr/bin/mv "$@"'
	standin rm 'echo "rm $*" >> "$RIG/log"; exec /usr/bin/rm "$@"'
	standin sleep 'echo "sleep $*" >> "$RIG/log"; exit 0'
	standin fakeshell 'printf "%s\n" "$@" > "$RIG/final.args"
/usr/bin/env > "$RIG/final.env"
echo "$PWD" > "$RIG/final.pwd"
umask > "$RIG/final.umask"
ulimit -u > "$RIG/final.nproc"
if [ "$1" = "-c" ]; then exec /bin/bash -c "$2"; fi
exit 0'
	# andrux's users as the installer writes them, by base-layout's own words
	# from the stand-in id, their homes where this copy of the tree is; then a
	# group of the kind an owner adds
	"$SH_FORM" "$R/usr/bin/base-layout" passwd > "$R/etc/passwd" && "$SH_FORM" "$R/usr/bin/base-layout" group > "$R/etc/group" ||
		{ echo "the rig could not write the users' files: nothing ran"; exit 2; }
	# the take, as the installer makes it: the main user's line, and inet
	# naming it, which every user gets
	printf '%s\n' "sys:x:3:3::$R/home/sys:" >> "$R/etc/passwd"
	/usr/bin/sed -i '/^inet:x:3003:/s/$/,sys/' "$R/etc/group"
	printf '%s\n' 'media_rw:x:1023:sys' >> "$R/etc/group"
	# the door and the boot entry: bionicbox's rig build, as the base's links
	/usr/bin/cp "$RIG_BIONICBOX" "$R/usr/bin/bionicbox"
	/usr/bin/ln -s bionicbox "$R/usr/bin/enter"
	/usr/bin/ln -s bionicbox "$R/usr/bin/initrc"
	# root's own shell, busybox's ash by its line, a stand-in as the others' is
	printf '%s\n' '#!/bin/bash' "exec $RIG/bin/fakeshell \"\$@\"" > "$R/usr/bin/ash"; /usr/bin/chmod 755 "$R/usr/bin/ash"
	: > "$RIG/log"
}

# The door, started as a phone's root shell would: view the caller's own view
# of the mounts, init or app; uid its number.
door() { # door <view> <uid> <words...>
	local view=$1 uid=$2
	shift 2
	printf 'Name:\tsh\nUid:\t%s\t%s\t%s\t%s\n' "$uid" "$uid" "$uid" "$uid" > "$RIG/proc/self/status"
	if [ "$view" = init ]; then
		/usr/bin/ln -sfn "$INIT" "$RIG/proc/self/ns/mnt"; /usr/bin/cp "$RIG/views/init.mountinfo" "$RIG/proc/self/mountinfo"
	else
		/usr/bin/ln -sfn "$APPV" "$RIG/proc/self/ns/mnt"; /usr/bin/cp "$RIG/views/app.mountinfo" "$RIG/proc/self/mountinfo"
	fi
	(
		/usr/bin/mkdir -p "$RIG/proc/$BASHPID/ns"
		/usr/bin/ln -sfn "$(/usr/bin/readlink "$RIG/proc/self/ns/mnt")" "$RIG/proc/$BASHPID/ns/mnt"
		cd "${CWD:-/}"
		umask "${CALLER_UMASK:-022}"
		# no exec: this subshell stays the door's parent, the caller
		/usr/bin/env -i BIONICBOX_RIG=$RIG TERM=xterm-256color COLORTERM=truecolor MY_OWN_NAME="${OWN:-1}" LD_LIBRARY_PATH=/evil-dir FROM_CALLER=leak ENTER_C=stale ENTER_DIR=/stale \
			"${DOORPATH:-$RIG/root/usr/bin/$PROG}" "$@"
		exit $?
	) > "$RIG/out" 2> "$RIG/err" < /dev/null
	rc=$?
}
# A line of root's that acts: the door's first start of itself again by env
# acts on nothing, and the name asked of chpst as a number drops nothing.
acted() { /usr/bin/grep -cE '^(mount|mkdir|chmod|chown|setfattr|cp|drop|nsenter|ln|mv|rm|setsid) ' "$RIG/log"; }
# a drop into the user's part
drops() { /usr/bin/grep -c '^drop ' "$RIG/log"; }
exact() { /usr/bin/grep -qxF -- "$2" "$1"; }
# the users' files: no lock left, and nothing beside them but what $1 names
nobeside() { [ -z "$(/usr/bin/find "$R/etc" -maxdepth 1 \( -name 'passwd?*' -o -name 'group?*' \) ! -name "${1:-none}" -print)" ]; }

run_case() {
	case_n=$1
	[ "$only" = all ] || [ "$only" = "$case_n" ] || return 1
	fresh
	return 0
}

# the cases, by topic
. "$HERE/test/enter-rig-door.sh"
. "$HERE/test/enter-rig-boot.sh"
. "$HERE/test/enter-rig-ram.sh"
. "$HERE/test/enter-rig-users.sh"
. "$HERE/test/enter-rig-env.sh"
. "$HERE/test/enter-rig-group.sh"
. "$HERE/test/enter-rig-android.sh"
. "$HERE/test/enter-rig-net.sh"
. "$HERE/test/enter-rig-solo.sh"
. "$HERE/test/enter-rig-storage.sh"
. "$HERE/test/enter-rig-kept.sh"

if [ -n "${RIG_KEEP:-}" ]; then echo "kept: $RIG"; else case $RIG in /tmp/enter-rig.[0-9]*) /usr/bin/rm -rf "$RIG" ;; esac; fi
/usr/bin/rm -rf /tmp/enter-rig-build.$$ /tmp/enter-rig-build.$$.log
echo "enter-rig: $pass passed, $fail failed, under $SH_FORM, $(/usr/bin/date '+%F %T')"
[ "$pass" -gt 0 ] || { echo "no check ran: no case is called '$only'"; exit 2; }
[ "$fail" = 0 ]
