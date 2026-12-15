#!/bin/bash
# enter-rig.sh: the door's own logic, on a Linux machine, never a phone. A copy
# of tree/ under /tmp whose every /system/bin and /proc names a scratch folder
# of stand-ins: nothing here is root, nothing mounts, and each stand-in writes
# the line it was handed into a log, which the cases read.
#
# What it can't show: what the kernel does with a line. The door runs under
# the base's busybox, $R/usr/bin/busybox here a stand-in that hands each
# applet to the stand-in of its name, so the door's shebang and every tool it
# names by that path land in the scratch folder; sh among them runs RIG_SH.
# The mount lines are carried from lines that ran on phones.
#
# Inside a stand-in only shell builtins and full paths: a stand-in that names
# a tool bare, with the stand-ins first in PATH, starts itself without end.
# So the rig refuses to run outside a scope that caps its tasks and memory:
#   systemd-run --user --scope -q -p TasksMax=300 -p MemoryMax=1G timeout 600 bash test/enter-rig.sh
# One case alone: add its number, as  bash test/enter-rig.sh 2
# Under another shell than bash: RIG_SH, its full path, as
#   RIG_SH=$HOME/tmp/andrux-switch/bin/ash bash test/enter-rig.sh
# a busybox's ash, the shell the door runs under on a phone. The rig reads it once and writes the path into
# the stand-ins' text, since the door's own env -i would wipe a variable.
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

# zygote <pid> <first word> <four Uid numbers> <PPid> <environ, printf's form>:
# a process of Android's as the kernel's files show it, its command line's
# first word the name a zygote gives itself, its status's Name main as zygote's
zygote() {
	/usr/bin/mkdir -p "$RIG/proc/$1"
	printf '%s\0--start-system-server\0' "$2" > "$RIG/proc/$1/cmdline"
	set -- "$1" "$2" $3 "$4" "$5"
	printf 'Name:\tmain\nUmask:\t0077\nState:\tS (sleeping)\nTgid:\t%s\nPid:\t%s\nPPid:\t%s\nUid:\t%s\t%s\t%s\t%s\nGid:\t0\t0\t0\t0\n' "$1" "$1" "$7" "$3" "$4" "$5" "$6" > "$RIG/proc/$1/status"
	printf "$8" > "$RIG/proc/$1/environ"
}

fresh() {
	case $RIG in /tmp/enter-rig.[0-9]*) ;; *) echo "the rig's folder has no name of its own: $RIG"; exit 2 ;; esac
	/usr/bin/rm -rf "$RIG"
	/usr/bin/mkdir -p "$RIG/bin" "$RIG/proc/self/ns" "$RIG/proc/1/ns" "$RIG/views" "$RIG/t" "$RIG/tu/projects" "$RIG/tu/res"
	/usr/bin/cp -R "$TREE" "$RIG/root"
	local f
	for f in usr/bin/enter usr/bin/initrc usr/lib/base/environ.sh usr/lib/base/users.sh usr/bin/base-layout; do
		/usr/bin/sed -i -e "s|^#!/data/andrux/usr/bin/busybox sh|#!$RIG/root/usr/bin/busybox sh|" -e "s|/system/bin|$RIG/bin|g" -e "s|/proc/|$RIG/proc/|g" -e "s|/dev/shm|$RIG/dev/shm|g" "$RIG/root/$f"
	done
	# the base's busybox: each applet handed to the stand-in of its name
	printf '%s\n' '#!/bin/bash' "RIG=$RIG" 'a=$1; shift; exec "$RIG/bin/$a" "$@"' > "$RIG/root/usr/bin/busybox"
	/usr/bin/chmod 755 "$RIG/root/usr/bin/busybox"
	/usr/bin/chmod 755 "$RIG/root/usr/bin/enter" "$RIG/root/usr/bin/initrc"
	PROG=enter
	R=$RIG/root
	BBX=$R/usr/bin/busybox
	# the system as a phone would hold it
	/usr/bin/mkdir -p "$R/tmp" "$R/run" "$R/home/bin/projects" "$R/home/bin/res" "$R/home/bin/.config/environment.d" "$R/root" \
		"$R/etc/security" "$R/etc/skel"
	printf '%s\n' "shell $RIG/bin/fakeshell" 'pass MY_OWN_NAME' >> "$R/etc/enter.conf"
	printf '%s\n' '# shadow' "ENV_SUPATH	PATH=$R/usr/bin:$RIG/t/rootonly:$RIG/t/files/usr/bin" "ENV_PATH	PATH=$R/usr/bin:$RIG/t/files/usr/bin" > "$R/etc/login.defs"
	printf '%s\n' '# every session' 'LANG=en_US.UTF-8' "  export PREFIX=$RIG/t/files/usr" 'BOTH=system-wide' 'TERM=dumb' 'HOME=/nowhere' 'no line of a name' "SINGLE='one quoted'" > "$R/etc/environment"
	printf '%s\n' 'BOTH=early' 'QUOTED="two words"' > "$R/home/bin/.config/environment.d/10-a.conf"
	printf '%s\n' 'BOTH=own' > "$R/home/bin/.config/environment.d/20-b.conf"
	printf '%s\n' 'BOTH=not a .conf' > "$R/home/bin/.config/environment.d/30-c.txt"
	printf '%s\n' 'skel file' > "$R/etc/skel/.profile"
	# the kernel's files
	printf 'Name:\tsh\nUid:\t0\t0\t0\t0\nGid:\t0\t0\t0\t0\n' > "$RIG/proc/self/status"
	printf '%s\n' '21 1 253:0 / / rw shared:1 - ext4 /dev/root rw' '22 21 0:5 / /data rw shared:46 - f2fs /dev/block/dm-48 rw' '23 21 0:6 / /proc rw - proc proc rw' > "$RIG/views/init.mountinfo"
	/usr/bin/sed 's/ shared:/ master:/' "$RIG/views/init.mountinfo" > "$RIG/views/app.mountinfo"
	/usr/bin/ln -s "$INIT" "$RIG/proc/1/ns/mnt"
	/usr/bin/ln -s / "$RIG/proc/1/root"
	# Android's source, as a Samsung phone held it in 2026-12: init's file PATH and
	# its boot stamps alone, its PATH told apart here; zygote64's, root's child
	# of init, two names of AOSP's list, and what no session may take from it
	printf 'PATH=/init/bin:/system/bin\0FIRST_STAGE_STARTED_AT=1\0ANDROID_ROOT=/init-root\0' > "$RIG/proc/1/environ"
	zygote 700 zygote64 '0 0 0 0' 1 'PATH=/product/bin:/system/bin\0ANDROID_ROOT=/system\0BOOTCLASSPATH=/apex/a.jar:/apex/b.jar\0HOME=/\0TERM=linux\0VENDOR_ONLY=1\0LD_PRELOAD=/evil.so\0bad name=1\0ENTER_C=evil\0ANDROID_SOCKET_zygote=12\0'
	echo -1000 > "$RIG/proc/self/oom_score_adj"
	/usr/bin/mkdir -p "$RIG/proc/sys/kernel/random" "$RIG/dev"
	echo 0a1b2c3d-4e5f-6789-abcd-ef0123456789 > "$RIG/proc/sys/kernel/random/uuid"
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
"-u root") echo 0 ;; "-u bin") echo 2 ;; "-u system") echo 1000 ;; "-u shell") echo 2000 ;; "-u nobody") echo 9999 ;;
"-nu 0") echo root ;; "-nu 2") echo bin ;; "-nu 1000") echo system ;; "-nu 2000") echo shell ;; "-nu 9999") echo nobody ;;
"-g root") echo 0 ;; "-g bin") echo 2 ;; "-g system") echo 1000 ;; "-g shell") echo 2000 ;; "-g inet") echo 3003 ;; "-g nobody") echo 9999 ;;
"-gn root") echo root ;; "-gn bin") echo bin ;; "-gn system") echo system ;; "-gn shell") echo shell ;; "-gn inet") echo inet ;; "-gn nobody") echo nobody ;;
"-un ")
	u=; while read -r k v rest; do [ "$k" != Uid: ] || { u=$v; break; }; done < "$RIG/proc/self/status"
	case $u in 0) echo root ;; 2) echo bin ;; 1000) echo system ;; 2000) echo shell ;; 9999) echo nobody ;; *) echo "id: unknown ID $u" >&2; exit 1 ;; esac ;;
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
if [ -e "$RIG/fail-chown-users" ]; then case ${@: -1} in */etc/passwd+|*/etc/group+) exit 1 ;; esac; fi
exit 0'
	standin rmdir 'echo "rmdir $*" >> "$RIG/log"; exec /usr/bin/rmdir "$@"'
	standin setfattr 'echo "setfattr $*" >> "$RIG/log"; [ ! -e "$RIG/fail-setfattr" ] || exit 1; exit 0'
	standin cat 'exec /usr/bin/cat "$@"'
	standin setsid 'echo "setsid $*" >> "$RIG/log"; exec "$@"'
	standin ln 'echo "ln $*" >> "$RIG/log"; [ ! -e "$RIG/fail-ln" ] || exit 1
# what the linked file holds, each byte as od names it: a line break shows as \n
[ ! -f "$1" ] || echo "ln-src $(/usr/bin/od -An -c "$1" | /usr/bin/tr -d " \n")" >> "$RIG/log"
exec /usr/bin/ln "$@"'
	standin mv 'echo "mv $*" >> "$RIG/log"; [ ! -e "$RIG/fail-mv" ] || exit 1
if [ -e "$RIG/fail-mv-passwd" ]; then case ${@: -1} in */etc/passwd) exit 1 ;; esac; fi
exec /usr/bin/mv "$@"'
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
	# group of the kind his phones add
	"$SH_FORM" "$R/usr/bin/base-layout" passwd > "$R/etc/passwd" && "$SH_FORM" "$R/usr/bin/base-layout" group > "$R/etc/group" ||
		{ echo "the rig could not write the users' files: nothing ran"; exit 2; }
	printf '%s\n' 'media_rw:x:1023:bin' >> "$R/etc/group"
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
		cd /
		umask "${CALLER_UMASK:-022}"
		# no exec: this subshell stays the door's parent, the caller
		/usr/bin/env -i TERM=xterm-256color COLORTERM=truecolor MY_OWN_NAME=1 LD_LIBRARY_PATH=/evil-dir FROM_CALLER=leak ENTER_C=stale ENTER_DIR=/stale \
			"${DOORPATH:-$RIG/root/usr/bin/$PROG}" "$@"
		exit $?
	) > "$RIG/out" 2> "$RIG/err" < /dev/null
	rc=$?
}
# A line of root's that acts: the door's first start of itself again by env
# acts on nothing, and the name asked of chpst as a number drops nothing.
acted() { /usr/bin/grep -E '^(mount|mkdir|chmod|chown|setfattr|cp|chpst|nsenter|ln|mv|rm|setsid) ' "$RIG/log" | /usr/bin/grep -cv ' id -un$'; }
# a drop into the user's part
drops() { /usr/bin/grep -c '^chpst .* --landed' "$RIG/log"; }
exact() { /usr/bin/grep -qxF -- "$2" "$1"; }
# the users' files: no lock left, and nothing beside them but what $1 names
nolock() { [ ! -e "$R/etc/passwd.lock" ] && [ ! -e "$R/etc/group.lock" ]; }
nobeside() { [ -z "$(/usr/bin/find "$R/etc" -maxdepth 1 \( -name 'passwd?*' -o -name 'group?*' \) ! -name "${1:-none}" -print)" ]; }

run_case() {
	case_n=$1
	[ "$only" = all ] || [ "$only" = "$case_n" ] || return 1
	fresh
	return 0
}

# 1. A nsenter that leaves the door outside init's view: nothing entered.
if run_case 1; then
	: > "$RIG/mutant-nsenter"
	door app 0
	want "not in init's view: exit 1" [ "$rc" = 1 ]
	want "its line says so" has "$RIG/err" "does not stand in init's own view"
	want "nothing made" [ "$(lines "$RIG/log" 'mkdir ')" = 0 ]
	want "no drop" [ "$(drops)" = 0 ]
	want "no shell" [ ! -e "$RIG/final.args" ]
fi
# 2. The door's own word typed by hand outside init's view: nothing entered.
if run_case 2; then
	door app 0 --in-init bin
	want "exit 1" [ "$rc" = 1 ]
	want "its line says so" has "$RIG/err" "does not stand in init's own view"
	want "no drop" [ "$(drops)" = 0 ]
fi

# 5. A login as the default user, from a root shell in init's own view.
if run_case 5; then
	door init 0
	want "exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "silent" [ ! -s "$RIG/err" ]
	want "in init's view already: no nsenter" [ "$(lines "$RIG/log" 'nsenter ')" = 0 ]
	want "no view of its own: nothing mounted" [ "$(lines "$RIG/log" 'mount ')" = 0 ]
	want "the door started again with an empty environment" has "$RIG/log" "env -i <4 values> $BBX sh $RIG/root/usr/bin/enter"
	want "the drop, with the groups of its file" has "$RIG/log" "chpst -u :2:2:3003:1023 $BBX sh $R/usr/bin/enter --landed"
	want "the door started by the rig's shell" has "$RIG/shells" "$SH_FORM $RIG/root/usr/bin/enter"
	want "the user's part by the rig's shell" has "$RIG/shells" "$SH_FORM $RIG/root/usr/bin/enter --landed"
	want "the shell, as a login" [ "$(/usr/bin/cat "$RIG/final.args")" = "-l" ]
	want "HOME" has "$RIG/final.env" "HOME=$R/home/bin"
	want "USER" has "$RIG/final.env" "USER=bin"
	want "LOGNAME" has "$RIG/final.env" "LOGNAME=bin"
	want "SHELL" has "$RIG/final.env" "SHELL=$RIG/bin/fakeshell"
	want "PATH: andrux's, the list's, then init's, and no more" has "$RIG/final.env" "PATH=$R/usr/bin:$RIG/t/files/usr/bin:/product/bin:/system/bin"
	want "PATH without su's addition" hasnt "$RIG/final.env" "/data/adb/ksu/bin"
	want "Android's own, by name" has "$RIG/final.env" "BOOTCLASSPATH=/apex/a.jar:/apex/b.jar"
	want "TMPDIR the tree's own tmp" has "$RIG/final.env" "TMPDIR=$R/tmp"
	want "and the other" has "$RIG/final.env" "ANDROID_ROOT=/system"
	want "a name of Android's source not on the list left out" hasnt "$RIG/final.env" "VENDOR_ONLY"
	want "nor its loader's" hasnt "$RIG/final.env" "evil.so"
	want "nor its TERM" hasnt "$RIG/final.env" "TERM=linux"
	want "nothing the drop's tool set by itself" hasnt "$RIG/final.env" "CHPST_OWN"
	want "etc/environment's variable" has "$RIG/final.env" "LANG=en_US.UTF-8"
	want "the user's own environment.d wins, its later file over its earlier" exact "$RIG/final.env" "BOTH=own"
	want "a value's quotes taken off" exact "$RIG/final.env" "QUOTED=two words"
	want "single ones too" exact "$RIG/final.env" "SINGLE=one quoted"
	want "a leading export taken off" exact "$RIG/final.env" "PREFIX=$RIG/t/files/usr"
	want "a file not .conf left out" hasnt "$RIG/final.env" "not a .conf"
	want "a line of no NAME=value left out" hasnt "$RIG/final.env" "no line of a name"
	want "the caller's terminal wins over a file" has "$RIG/final.env" "TERM=xterm-256color"
	want "a name of enter.conf's pass" has "$RIG/final.env" "MY_OWN_NAME=1"
	want "HOME is no file's to set" hasnt "$RIG/final.env" "/nowhere"
	want "nothing of the door's own left" hasnt "$RIG/final.env" "ENTER_"
	want "nothing else of the caller's" hasnt "$RIG/final.env" "FROM_CALLER"
	want "no library path of the caller's" hasnt "$RIG/final.env" "evil-dir"
	want "nor in a program root runs" hasnt "$RIG/log" "LEAK"
	want "init's HOME not taken" hasnt "$RIG/final.env" "HOME=/su-set-this"
	want "in its home" [ "$(/usr/bin/cat "$RIG/final.pwd")" = "$R/home/bin" ]
	want "umask 022" [ "$(/usr/bin/cat "$RIG/final.umask")" = 0022 ]
	want "a normal process for the kernel's pick" [ "$(/usr/bin/cat "$RIG/proc/self/oom_score_adj")" = 0 ]
	want "no home made" [ "$(lines "$RIG/log" 'mkdir '"$R/home")" = 0 ]
	/usr/bin/cp "$RIG/log" /tmp/enter-rig.login.log
fi

# 6. The same from a root shell in another view, as a terminal app's su: into init's view, nothing of its own.
if run_case 6; then
	door app 0
	want "exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "into init's view, one line" has "$RIG/log" "nsenter --mount=$RIG/proc/1/ns/mnt -- $BBX sh $RIG/root/usr/bin/enter --in-init bin"
	want "its part in init's view by the rig's shell" has "$RIG/shells" "$SH_FORM $RIG/root/usr/bin/enter --in-init bin"
	want "no view of its own: nothing mounted" [ "$(lines "$RIG/log" 'mount ')" = 0 ]
	want "the drop" has "$RIG/log" "chpst -u :2:2:3003:1023"
	want "the shell" [ "$(/usr/bin/cat "$RIG/final.args")" = "-l" ]
fi

# 7. One command: its words, its output and its exit code are its own.
if run_case 7; then
	door init 0 -c 'echo "to out: $HOME"; echo to-err >&2; exit' 7
	want "the command's exit code, got $rc" [ "$rc" = 7 ]
	want "its output alone on the output" [ "$(/usr/bin/cat "$RIG/out")" = "to out: $R/home/bin" ]
	want "its error line" has "$RIG/err" "to-err"
	want "the command, every word after -c as one" [ "$(/usr/bin/sed -n 2p "$RIG/final.args")" = 'echo "to out: $HOME"; echo to-err >&2; exit 7' ]
	want "a caller's stale ENTER_C never read" hasnt "$RIG/final.args" "stale"
	door init 0 bin -c "printf '%s|' \"a  b\" 'c\$(id)' \"\$(echo sub)\""
	want "quotes, blanks and a dollar travel as typed" [ "$(/usr/bin/cat "$RIG/out")" = 'a  b|c$(id)|sub|' ]
fi

# 8. A first entry: the home made by root, login.defs' HOME_MODE, 0700 without it, its folder's label, skel copied as the user.
if run_case 8; then
	/usr/bin/mkfifo "$R/etc/skel/pipe"
	/usr/bin/mkdir -m 700 "$R/etc/skel/.ssh"
	/usr/bin/ln -s .profile "$R/etc/skel/link"
	door init 0 nobody
	want "a pipe in skel passed over, said" has "$RIG/err" "not copied into the new home, no file, link or folder: $R/etc/skel/pipe"
	want "and not made" [ ! -e "$R/home/nobody/pipe" ]
	want "a folder in skel made with its mode" [ "$(/usr/bin/stat -c %a "$R/home/nobody/.ssh")" = 700 ]
	want "a link in skel made again" [ "$(/usr/bin/readlink "$R/home/nobody/link")" = .profile ]
	want "exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "mkdir" has "$RIG/log" "mkdir $R/home/nobody"
	want "its mode, 0700 with no HOME_MODE" has "$RIG/log" "chmod 0700 $R/home/nobody"
	want "its owner" has "$RIG/log" "chown 9999:9999 $R/home/nobody"
	want "its label its folder's: none set" hasnt "$RIG/log" "setfattr -n security.selinux -v u:object_r:media_rw_data_file:s0 $R/home/nobody"
	want "the drop, with inet where no file lists groups" has "$RIG/log" "chpst -u :9999:9999:3003"
	want "skel copied" [ -f "$R/home/nobody/.profile" ]
	want "HOME" has "$RIG/final.env" "HOME=$R/home/nobody"
	door init 0 nobody
	want "a second entry makes nothing" [ "$(lines "$RIG/log" "mkdir $R/home/nobody")" = 1 ]
	door init 0 9999 -c 'echo $USER'
	want "by its number, the same user" [ "$(/usr/bin/cat "$RIG/out")" = nobody ]
	# a user of etc/passwd alone: by its name and by its number, one name and one home
	printf '%s\n' "alice:x:7777:7777::$R/home/alice:" >> "$R/etc/passwd"
	door init 0 alice -c 'echo "$USER $HOME"'
	want "a name of etc/passwd" [ "$(/usr/bin/cat "$RIG/out")" = "alice $R/home/alice" ]
	want "its number in the drop, and no group etc/group gives it" has "$RIG/log" "chpst -u :7777:7777"
	door init 0 7777 -c 'echo "$USER $HOME"'
	want "by its number, its line's name" [ "$(/usr/bin/cat "$RIG/out")" = "alice $R/home/alice" ]
	door init 0 4321 -c 'echo "$USER $HOME"'
	want "a number with no name anywhere goes by the number" [ "$(/usr/bin/cat "$RIG/out")" = "4321 $R/home/4321" ]
	printf 'HOME_MODE\t0750\n' >> "$R/etc/login.defs"
	door init 0 5432 -c true
	want "login.defs' HOME_MODE" has "$RIG/log" "chmod 0750 $R/home/5432"
fi

# 9. Root: no drop; login.defs' ENV_SUPATH its PATH.
if run_case 9; then
	door init 0 root
	want "exit 0" [ "$rc" = 0 ]
	want "no su" [ "$(drops)" = 0 ]
	want "root's own part by the rig's shell" has "$RIG/shells" "$SH_FORM $RIG/root/usr/bin/enter --landed"
	want "HOME" has "$RIG/final.env" "HOME=$R/root"
	want "ENV_SUPATH's own folder on PATH" has "$RIG/final.env" "PATH=$R/usr/bin:$RIG/t/rootonly:"
	door init 0 shell -c 'echo $PATH'
	want "shell has it too" has "$RIG/out" "$RIG/t/rootonly"
	door init 0 bin -c 'echo $PATH'
	want "bin has not" hasnt "$RIG/out" "$RIG/t/rootonly"
fi

# 10. Not root: one line, and nothing at all runs.
if run_case 10; then
	door app 2000
	want "exit 1" [ "$rc" = 1 ]
	want "its line" has "$RIG/err" "it is run by root, and this shell is uid 2000"
	want "one line only" [ "$(/usr/bin/wc -l < "$RIG/err")" = 1 ]
	want "no line of root's ran" [ "$(acted)" = 0 ]
	door app 2000 --in-init bin
	want "the door's own word, not root: exit 1" [ "$rc" = 1 ]
	want "nothing ran" [ "$(acted)" = 0 ]
fi

# 11. Words the door refuses, each with nothing run.
if run_case 11; then
	for w in "nosuch" "-c" "bin shell" "--nosuch" "a/b" "-x" "../x" "bin;id"; do
		door init 0 $w
		want "refused: $w" [ "$rc" = 1 ]
		want "nothing ran: $w" [ "$(acted)" = 0 ]
	done
	door init 2 --landed
	want "--landed without its values: exit 1" [ "$rc" = 1 ]
	want "nothing started" [ ! -e "$RIG/final.args" ]
fi

# 12. The guide: every line root would run, and none runs; the same lines a real entry then runs.
if run_case 12; then
	door app 2000 --guide nobody
	want "exit 0 as any user" [ "$rc" = 0 ]
	want "no line of root's ran" [ "$(acted)" = 0 ]
	want "nothing made" [ ! -e "$R/home/nobody" ]
	/usr/bin/sed -n 's/^    //p' "$RIG/err" > "$RIG/guide.lines"
	door init 0 nobody
	want "the real entry: exit 0" [ "$rc" = 0 ]
	n=0
	while IFS= read -r ln; do
		case $ln in
		"nsenter "*) g="$BBX nsenter ${ln#nsenter }" ;;
		"mkdir "*|"chmod "*|"chown "*|"setfattr "*) g="${ln%% *} ${ln#* }"; case $ln in "mkdir $R/home"*|"chmod 0700 $R/home"*|"chown 9999:9999 $R/home"*|"setfattr "*) g="$BBX $ln" ;; esac ;;
		# the users' files written anew and renamed: each rename by its own line
		"mv "*) g="$BBX $ln" ;;
		*) continue ;;
		esac
		n=$((n + 1))
		has "$RIG/guide.lines" "$g" || bad "a line that ran is not in the guide: $g"
	done < "$RIG/log"
	want "lines compared: $n" [ "$n" -ge 9 ]
	: > "$RIG/log"
	door app 2000 --guide
	want "the guide shows the way into init's view" has "$RIG/err" "$BBX nsenter --mount=$RIG/proc/1/ns/mnt -- $BBX sh $R/usr/bin/enter --in-init"
	want "and ran nothing" [ "$(acted)" = 0 ]
	want "the guide names the drop" has "$RIG/guide.lines" "$BBX chpst -u :9999:9999:3003 $BBX sh $R/usr/bin/enter --landed"
fi

# 14. Fallbacks that never lock the way in.
if run_case 14; then
	/usr/bin/rm "$RIG/proc/1/environ" "$RIG/proc/700/environ"
	printf '%s\n' 'shell /no/such/shell' >> "$R/etc/enter.conf"
	printf '%s\n' 'UMASK 9' >> "$R/etc/login.defs"
	door init 0 -c 'echo "$PATH|$SHELL|$(umask)"'
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "Android's default PATH" has "$RIG/out" ":/product/bin:/apex/com.android.runtime/bin:"
	want "said so" has "$RIG/err" "Android's own PATH could not be read"
	want "Android's sh in the missing shell's place" has "$RIG/out" "|$RIG/bin/sh|"
	want "said so too" has "$RIG/err" "goes in its place"
	um=$(/usr/bin/cat "$RIG/out")
	want "022 where the file holds no umask" umask_is "${um##*|}" 022
fi

# 15. Values: another default user, another umask, the ceilings.
if run_case 15; then
	printf '%s\n' 'user bin' 'user nobody' >> "$R/etc/enter.conf"
	printf '%s\n' 'UMASK		027' >> "$R/etc/login.defs"
	# ceilings below the rig's own, which no plain user may raise
	before=$(ulimit -u)
	printf '%s\n' '# pam_limits' "*	-	nproc	$((before - 10))" "@media_rw	soft	nproc	$((before - 20))" "bin	soft	nproc	$((before - 30))" "nobody	soft	nofile	5" > "$R/etc/security/limits.conf"
	door init 0 -c 'echo "$USER $(umask)"'
	want "the default user and the umask of the files" [ "$(/usr/bin/cat "$RIG/out")" = "nobody 0027" ]
	want "the ceiling of *, for a user no other line names" [ "$(/usr/bin/cat "$RIG/final.nproc")" = "$((before - 10))" ]
	door init 0 bin -c true
	want "a user's own line over its group's and *'s" [ "$(/usr/bin/cat "$RIG/final.nproc")" = "$((before - 30))" ]
	/usr/bin/sed -i '/^bin	/d' "$R/etc/security/limits.conf"
	door init 0 bin -c true
	want "a group's line, @media_rw, over *'s" [ "$(/usr/bin/cat "$RIG/final.nproc")" = "$((before - 20))" ]
	want "the binds in the new default's home, which has none: said, not made" [ "$(/usr/bin/grep -c "$RIG/tu/projects" "$RIG/mounts")" = 0 ]
	door init 0 system -c true
	want "system takes no ceiling from every user's file" [ "$(/usr/bin/cat "$RIG/final.nproc")" = "$before" ]
	door init 0 root -c true
	want "root none" [ "$(/usr/bin/cat "$RIG/final.nproc")" = "$before" ]
fi

# 17. This entry's shell, as su's -s.
if run_case 17; then
	door init 0 --shell "$RIG/bin/sh" bin -c 'echo "via $0"'
	want "exit 0, got $rc: $(/usr/bin/head -2 "$RIG/err")" [ "$rc" = 0 ]
	want "run by the shell named, not the configured one" [ ! -e "$RIG/final.args" ]
	want "its output" has "$RIG/out" "via "
	want "nothing of the door's own left in it" [ "$(door init 0 --shell "$RIG/bin/sh" bin -c 'echo "${ENTER_SHELL-none}"'; /usr/bin/cat "$RIG/out")" = none ]
	for w in "relative/sh" "/a b" "/x/../y"; do
		door init 0 --shell "$w" bin -c true
		want "a shell refused: $w" [ "$rc" = 1 ]
	done
fi

# 18. The boot entry, initrc: dinit started from a caller that gives it
# nothing, a payload's environment, another view, a umask of its own; dinit
# in init's view with the one environment; a second call starts nothing.
# dinit and dinitctl are stand-ins: dinit writes what it was handed and is up
# at once; dinitctl list answers while it is up.
dinitstand() {
	/usr/bin/mkdir -p "$R/var/log" "$RIG/proc/self/attr"
	printf '%s\n' 'u:r:magisk:s0' > "$RIG/proc/self/attr/current"
	printf '%s\n' '/dev/block/dm-48 /data f2fs rw 0 0' > "$RIG/proc/mounts"
	printf '%s\n' '#!/bin/bash' "RIG=$RIG" 'case ${1-} in --version) echo "dinit stand-in"; exit 0 ;; esac
printf "%s\n" "$@" > "$RIG/dinit.args"; /usr/bin/env > "$RIG/dinit.env"; umask > "$RIG/dinit.umask"; : > "$RIG/dinit-up"' > "$R/usr/bin/dinit"
	printf '%s\n' '#!/bin/bash' "RIG=$RIG" 'echo "dinitctl $*" >> "$RIG/log"; [ -e "$RIG/dinit-up" ]' > "$R/usr/bin/dinitctl"
	printf '%s\n' '#!/bin/bash' "RIG=$RIG" 'echo "tmpfiles $*" >> "$RIG/log"; /usr/bin/env > "$RIG/tmpfiles.env"' > "$R/usr/bin/tmpfiles"
	/usr/bin/chmod 755 "$R/usr/bin/dinit" "$R/usr/bin/dinitctl" "$R/usr/bin/tmpfiles"
	# a real wait in the loop that waits for dinit, which starts in the background
	standin sleep 'echo "sleep $*" >> "$RIG/log"; [ "${1-}" != 0.5 ] || /usr/bin/sleep 0.05; exit 0'
}
if run_case 18; then
	dinitstand
	PROG=initrc
	CALLER_UMASK=027 door app 0
	want "exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "started again with an empty environment" has "$RIG/log" "env -i <1 values> $BBX sh $R/usr/bin/initrc"
	want "it went on in init's view" has "$RIG/log" "nsenter --mount=$RIG/proc/1/ns/mnt -- $BBX sh $R/usr/bin/initrc --in-init boot"
	want "dinit in its own session" has "$RIG/log" "setsid $R/usr/bin/dinit -s -o -q -l $R/var/log/dinit.log -t boot"
	want "run a RAM folder, its mode from the table" exact "$RIG/log" "mount -t tmpfs -o mode=755,nosuid,nodev tmpfs $R/run"
	want "tmp a RAM folder, its mode from the table" exact "$RIG/log" "mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs $R/tmp"
	want "run's owner from the table" exact "$RIG/log" "chown 0:0 $R/run"
	want "tmp's label from the table" exact "$RIG/log" "setfattr -n security.selinux -v u:object_r:media_rw_data_file:s0 $R/tmp"
	want "a new boot: tmpfiles' rules with --boot" exact "$RIG/log" "tmpfiles --create --remove --boot"
	want "tmpfiles in dinit's own environment" has "$RIG/tmpfiles.env" "PATH=$R/usr/bin:$RIG/t/rootonly:"
	want "sshd's environment in RAM, for an ordinary user" has "$R/run/sshd/android-environ.conf" "SetEnv PATH=\"$R/usr/bin:$RIG/t/files/usr/bin:/product/bin:/system/bin\" "
	want "with Android's own, by name" has "$R/run/sshd/android-environ.conf" "BOOTCLASSPATH=\"/apex/a.jar:/apex/b.jar\""
	want "and root, system and shell by a Match, ENV_SUPATH's own folder on their PATH" has "$R/run/sshd/android-environ.conf" "SetEnv PATH=\"$R/usr/bin:$RIG/t/rootonly:"
	want "the Match line" exact "$R/run/sshd/android-environ.conf" "Match User root,system,shell"
	want "/dev/shm a RAM folder, 1777" exact "$RIG/log" "mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs $RIG/dev/shm"
	want "made where it was not" [ -d "$RIG/dev/shm" ]
	want "etc/machine-id: the kernel's random id, 32 hex digits" [ "$(/usr/bin/cat "$R/etc/machine-id")" = 0a1b2c3d4e5f6789abcdef0123456789 ]
	want "0444" [ "$(/usr/bin/stat -c %a "$R/etc/machine-id")" = 444 ]
	want "tmpfiles before dinit" [ "$(/usr/bin/grep -n '^tmpfiles \|^setsid ' "$RIG/log" | /usr/bin/head -n 1 | /usr/bin/cut -d' ' -f1)" = "$(/usr/bin/grep -n '^tmpfiles ' "$RIG/log" | /usr/bin/cut -d' ' -f1)" ]
	want "its first service boot" [ "$(/usr/bin/tr '\n' ' ' < "$RIG/dinit.args")" = "-s -o -q -l $R/var/log/dinit.log -t boot " ]
	want "said" has "$RIG/out" "dinit runs; its services"
	want "the one umask, not the caller's" umask_is "$(/usr/bin/cat "$RIG/dinit.umask")" 022
	want "Android's own, by name" has "$RIG/dinit.env" "ANDROID_ROOT=/system"
	want "nothing else of Android's source" hasnt "$RIG/dinit.env" "VENDOR_ONLY"
	want "root's home" has "$RIG/dinit.env" "HOME=$R/root"
	want "TMPDIR the tree's own tmp" has "$RIG/dinit.env" "TMPDIR=$R/tmp"
	want "the one PATH" has "$RIG/dinit.env" "PATH=$R/usr/bin:$RIG/t/rootonly:$RIG/t/files/usr/bin:/product/bin:/system/bin"
	want "nothing of the caller's" hasnt "$RIG/dinit.env" "FROM_CALLER"
	want "nor its terminal" hasnt "$RIG/dinit.env" "TERM="
	want "nor its library path" hasnt "$RIG/dinit.env" "evil-dir"
	want "nor the boot entry's own marker" hasnt "$RIG/dinit.env" "INITRC="
	want "no caller's library path in a program it runs" hasnt "$RIG/log" "LEAK"
	: > "$RIG/log"
	door init 0
	want "a second call: exit 0" [ "$rc" = 0 ]
	want "says dinit runs" has "$RIG/out" "dinit runs already: nothing started"
	want "and starts nothing" [ "$(lines "$RIG/log" 'setsid ')" = 0 ]
	want "nor mounts anything" [ "$(lines "$RIG/log" 'mount ')" = 0 ]
fi

# 19. The boot entry refuses with one line where it can't go on, and starts
# nothing: not root, /data not there, no dinit, a context that may not run it;
# its guide as any user; a word it does not know.
if run_case 19; then
	dinitstand
	PROG=initrc
	door app 2000
	want "not root: exit 1" [ "$rc" = 1 ]
	want "its line" has "$RIG/err" "as root only, and this is uid 2000"
	want "no line of root's" [ "$(acted)" = 0 ]
	door app 2000 --guide
	want "the guide as any user: exit 0" [ "$rc" = 0 ]
	want "it shows dinit's line" has "$RIG/out" "$BBX setsid $R/usr/bin/dinit -s -o -q -l $R/var/log/dinit.log -t boot"
	want "and starts nothing" [ ! -e "$RIG/dinit.args" ]
	door init 0 --nosuch
	want "an unknown word: exit 2" [ "$rc" = 2 ]
	door init 0 'bad;name'
	want "no service name: exit 2" [ "$rc" = 2 ]
	: > "$RIG/proc/mounts"
	door init 0
	want "no /data: exit 1" [ "$rc" = 1 ]
	want "said" has "$RIG/err" "/data is not mounted yet"
	printf '%s\n' '/dev/block/dm-48 /data f2fs rw 0 0' > "$RIG/proc/mounts"
	/usr/bin/mv "$R/usr/bin/dinit" "$R/usr/bin/dinit.away"
	door init 0
	want "no dinit: exit 1" [ "$rc" = 1 ]
	want "said, with its way in" has "$RIG/err" "no service manager here"
	/usr/bin/mv "$R/usr/bin/dinit.away" "$R/usr/bin/dinit"
	printf '%s\n' '#!/bin/bash' 'echo "Permission denied"; exit 126' > "$R/usr/bin/dinit.ok"
	/usr/bin/mv "$R/usr/bin/dinit" "$R/usr/bin/dinit.keep"; /usr/bin/mv "$R/usr/bin/dinit.ok" "$R/usr/bin/dinit"; /usr/bin/chmod 755 "$R/usr/bin/dinit"
	door init 0
	want "a context that may not run dinit: exit 1" [ "$rc" = 1 ]
	want "said, with the context" has "$RIG/err" "dinit can't be run from SELinux context u:r:magisk:s0"
	want "nothing started" [ "$(lines "$RIG/log" 'setsid ')" = 0 ]
fi

# 20 and 21. A path that does not name this same file in init's own view: nothing runs, the door's or the boot entry's.
if run_case 20; then
	/usr/bin/rm "$RIG/proc/1/root"; /usr/bin/mkdir "$RIG/empty"; /usr/bin/ln -s "$RIG/empty" "$RIG/proc/1/root"
	door app 0
	want "the door: exit 1" [ "$rc" = 1 ]
	want "its line" has "$RIG/err" "does not name it in init's own view"
	want "nothing ran" [ "$(acted)" = 0 ]
fi
if run_case 21; then
	/usr/bin/rm "$RIG/proc/1/root"; /usr/bin/mkdir "$RIG/empty"; /usr/bin/ln -s "$RIG/empty" "$RIG/proc/1/root"
	dinitstand
	PROG=initrc
	door app 0
	want "the boot entry: exit 1" [ "$rc" = 1 ]
	want "its line" has "$RIG/err" "does not name this file in init's own view"
	want "nothing started" [ ! -e "$RIG/dinit.args" ]
	want "no line of root's" [ "$(acted)" = 0 ]
fi

# 43. The boot entry when dinit ended in the same boot: run and tmp are
# mounted, so they and what they hold are left, and no rule of the boot runs
# again; a mount or a label that fails stops it, nothing started.
if run_case 43; then
	dinitstand
	PROG=initrc
	printf '%s\n' "31 22 0:40 / $R/run rw - tmpfs tmpfs rw" "32 22 0:41 / $R/tmp rw - tmpfs tmpfs rw" "33 22 0:42 / $RIG/dev/shm rw - tmpfs tmpfs rw" >> "$RIG/views/init.mountinfo"
	printf '%s\n' ffffffffffffffffffffffffffffffff > "$R/etc/machine-id"
	door init 0
	want "the same boot: exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "nothing mounted again" [ "$(lines "$RIG/log" 'mount ')" = 0 ]
	want "no rule of the boot again" [ "$(lines "$RIG/log" 'tmpfiles ')" = 0 ]
	want "said" has "$RIG/out" "$R/tmp is a RAM folder already: left as it is"
	want "/dev/shm left as it is" has "$RIG/out" "/dev/shm is a RAM folder already: left as it is"
	want "a valid machine-id kept" [ "$(/usr/bin/cat "$R/etc/machine-id")" = ffffffffffffffffffffffffffffffff ]
	want "dinit started" has "$RIG/log" "setsid $R/usr/bin/dinit"
	/usr/bin/rm -f "$RIG/dinit-up"
	/usr/bin/sed -i '/ 0:4[012] /d' "$RIG/views/init.mountinfo"
	: > "$RIG/log"
	: > "$RIG/fail-mount"
	door init 0
	want "a mount that fails: exit 1, got $rc" [ "$rc" = 1 ]
	want "said" has "$RIG/err" "$R/run could not be mounted as a RAM folder"
	want "nothing started" [ "$(lines "$RIG/log" 'setsid ')" = 0 ]
	/usr/bin/rm "$RIG/fail-mount"
	: > "$RIG/log"
	: > "$RIG/fail-setfattr"
	door init 0
	want "a label that fails: exit 1, got $rc" [ "$rc" = 1 ]
	want "unmounted again" exact "$RIG/log" "umount $R/run"
	want "nothing started" [ "$(lines "$RIG/log" 'setsid ')" = 0 ]
	/usr/bin/rm "$RIG/fail-setfattr" "$R/usr/bin/tmpfiles"
	: > "$RIG/log"
	door init 0
	want "no tmpfiles: still started, exit $rc" [ "$rc" = 0 ]
	want "said" has "$RIG/out" "no tmpfiles"
fi

# 25. A home that can't be finished is taken away again, so the next entry makes it whole.
if run_case 25; then
	: > "$RIG/mutant-chown-fails"
	door init 0 nobody
	want "exit 1" [ "$rc" = 1 ]
	want "taken away again" [ ! -e "$R/home/nobody" ]
	/usr/bin/rm "$RIG/mutant-chown-fails"
	door init 0 nobody -c 'echo in'
	want "the next entry makes it whole" [ "$(/usr/bin/cat "$RIG/out")" = in ]
	want "with its skel" [ -f "$R/home/nobody/.profile" ]
fi

# 27. The boot entry's own word typed by hand outside init's view.
if run_case 27; then
	dinitstand
	PROG=initrc
	door app 0 --in-init
	want "exit 1" [ "$rc" = 1 ]
	want "its line" has "$RIG/err" "--in-init is its own word"
	want "nothing started" [ ! -e "$RIG/dinit.args" ]
fi

# 28. Files that would lock the way in: a default user's name gone bad, variables a shell keeps for itself.
if run_case 28; then
	printf 'user bin\r\n' >> "$R/etc/enter.conf"
	door init 0 -c 'echo "$USER"'
	want "a carriage return in the default user's file" [ "$(/usr/bin/cat "$RIG/out")" = bin ]
	printf '%s\n' 'user no such/name' >> "$R/etc/enter.conf"
	door init 0 root -c 'echo "$USER"'
	want "a bad default never stops a named user" [ "$(/usr/bin/cat "$RIG/out")" = root ]
	door init 0 -c 'echo "$USER"'
	want "and falls back to bin" [ "$(/usr/bin/cat "$RIG/out")" = bin ]
	want "saying so" has "$RIG/err" "bin goes in its place"
	printf 'HISTSIZE=abc\r\nKSH_VERSION=x\n' >> "$R/etc/environment"
	door init 0 -c 'echo in'
	want "a variable a shell keeps for itself reaches the session as plain environment" [ "$(/usr/bin/cat "$RIG/out")" = in ]
	want "as written" has "$RIG/final.env" "KSH_VERSION=x"
fi

# 29. A number is digits alone.
if run_case 29; then
	for w in 0x0 5k 010 00 2x; do
		door init 0 "$w" -c true
		want "refused: $w" [ "$rc" = 1 ]
		want "by its own line: $w" has "$RIG/err" "no user's number"
		want "nothing ran: $w" [ "$(acted)" = 0 ]
	done
	door init 0 0 -c 'echo "$USER"'
	want "0 itself is root" [ "$(/usr/bin/cat "$RIG/out")" = root ]
fi

# 30. Android's own variables by name alone: a name the source lacks is left out;
# conf/android adds names, never a loader's nor one the shell keeps for itself.
if run_case 30; then
	printf 'PATH=/system/bin\0' > "$RIG/proc/700/environ"
	printf 'PATH=/system/bin\0' > "$RIG/proc/1/environ"
	door init 0 -c 'echo "${ANDROID_ROOT-none}|${BOOTCLASSPATH-none}"'
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "names the source lacks left out, nothing in their place" [ "$(/usr/bin/cat "$RIG/out")" = "none|none" ]
	want "and nothing said of it" [ ! -s "$RIG/err" ]
	printf 'PATH=/system/bin\0ANDROID_ROOT=/system\0VENDOR_ONLY=1\0LD_PRELOAD=/evil.so\0HISTSIZE=5\0MY_OWN_NAME=android\0' > "$RIG/proc/700/environ"
	printf '%s\n' "# a maker's own" 'android VENDOR_ONLY LD_PRELOAD' 'android HISTSIZE MY_OWN_NAME' >> "$R/etc/enter.conf"
	door init 0 -c 'echo "${VENDOR_ONLY-none}|${ANDROID_ROOT-none}"'
	want "a name of conf/android handed, beside AOSP's" [ "$(/usr/bin/cat "$RIG/out")" = "1|/system" ]
	want "never a loader's" hasnt "$RIG/final.env" "evil.so"
	want "nor one the shell keeps for itself" hasnt "$RIG/final.env" "HISTSIZE=5"
	# the caller carries MY_OWN_NAME=1 and conf/pass names it: Android's value stays
	want "a name Android hands keeps Android's value over the caller's" has "$RIG/final.env" "MY_OWN_NAME=android"
fi

# 33. andrux's own users: etc/passwd first, by name and by number, with its
# line's home, shell and group; etc/group's members; Android's own id for a
# user it doesn't list; a line it can't take passed over, said, and the way
# in kept.
if run_case 33; then
	standin lineshell 'printf "%s\n" "$@" > "$RIG/final.args"
/usr/bin/env > "$RIG/final.env"
echo "$PWD" > "$RIG/final.pwd"
if [ "$1" = "-c" ]; then exec /bin/bash -c "$2"; fi
exit 0'
	/usr/bin/mkdir -p "$R/srv"
	printf '%s\n' "nobody:x:6666:6666::$R/home/nobody:" "radio:x:5555:5555:its own home and shell:$R/srv/radio:$RIG/bin/lineshell" "zed:x:12a:12::$R/home/zed:" >> "$R/etc/passwd"
	printf '%s\n' 'staff:x:50:radio,alice' 'audio:x:1005:bin' 'badgrp:x:x1:radio' >> "$R/etc/group"
	door init 0 nobody -c 'echo "$USER $HOME"'
	want "a name Android knows, etc/passwd's line first" [ "$(/usr/bin/cat "$RIG/out")" = "nobody $R/home/nobody" ]
	want "its line's number in the drop, not Android's 9999" has "$RIG/log" "chpst -u :6666:6666"
	door init 0 radio -c 'echo "$USER $HOME"'
	want "its line's home, made at the first entry" [ "$(/usr/bin/cat "$RIG/out")" = "radio $R/srv/radio" ]
	want "the home made where its line says" has "$RIG/log" "mkdir $R/srv/radio"
	want "its line's shell over every user's" has "$RIG/final.env" "SHELL=$RIG/bin/lineshell"
	want "the groups whose members name it, and no inet" has "$RIG/log" "chpst -u :5555:5555:50"
	want "a group line it can't take: said" has "$RIG/err" "the group 'badgrp' is passed over"
	/usr/bin/mkdir -p "$R/srv/radio/.config/environment.d"
	printf '%s\n' "SHELL=$RIG/bin/fakeshell" > "$R/srv/radio/.config/environment.d/x.conf"
	door init 0 radio -c true
	want "the user's own environment.d sets no shell: its line's" has "$RIG/final.env" "SHELL=$RIG/bin/lineshell"
	door init 0 5555 -c 'echo "$USER"'
	want "by its number, its line" [ "$(/usr/bin/cat "$RIG/out")" = radio ]
	door init 0 bin -c true
	want "bin's groups from etc/group, in its order" has "$RIG/log" "chpst -u :2:2:3003:1023:1005"
	door init 0 4321 -c true
	want "a number no line lists: its own group and inet" has "$RIG/log" "chpst -u :4321:4321:3003"
	door init 0 zed -c true
	want "a line with a number it can't take: passed over, said" has "$RIG/err" "the line of 'zed' is passed over: its number, '12a', is none"
	want "and no such user then: exit 1" [ "$rc" = 1 ]
	/usr/bin/sed -i "s|^bin:x:2:2::$R/home/bin:\$|bin:x:2:2::home/bin:|" "$R/etc/passwd"
	want "the rig broke bin's line" exact "$R/etc/passwd" "bin:x:2:2::home/bin:"
	: > "$RIG/log"
	door init 0 bin -c true
	want "bin's line broken: still entered, exit $rc" [ "$rc" = 0 ]
	want "bin's line broken: said" has "$RIG/err" "the line of 'bin' is passed over: its home, 'home/bin', is no full path"
	want "bin's line broken: by Android's id, its own group and inet" has "$RIG/log" "chpst -u :2:2:3003"
	/usr/bin/rm "$R/etc/passwd" "$R/etc/group"
	door init 0 -c true
	want "no etc/passwd at all: the default user still entered, exit $rc" [ "$rc" = 0 ]
fi

# 35. A user Android knows and no line lists: its lines written with its home,
# each file anew beside it under its lock, given the old file's owner and mode and
# label, and renamed over the old one, etc/group first; a second entry finds
# it listed, with the same groups, and writes nothing; a number Android has no
# name for is its own name; a line the door can't take still holds its name,
# so nothing is added twice; the guide writes nothing.
if run_case 35; then
	door init 0 nobody -c true
	want "a first entry: exit 0, got $rc" [ "$rc" = 0 ]
	want "its home made" [ -d "$R/home/nobody" ]
	want "each lock's file holds its pid and nothing after it, as shadow's" [ "$(/usr/bin/grep -c '^ln-src [0-9][0-9]*$' "$RIG/log")" = 2 ]
	want "its line in etc/passwd" exact "$R/etc/passwd" "nobody:x:9999:9999::$R/home/nobody:"
	want "its own group in etc/group" exact "$R/etc/group" "nobody:x:9999:"
	want "inet names it" exact "$R/etc/group" "inet:x:3003:bin,system,shell,nobody"
	want "the installer's users kept, in their order" [ "$(/usr/bin/cut -d: -f1 "$R/etc/passwd" | /usr/bin/tr '\n' ' ')" = "root bin system shell nobody " ]
	want "a group of his kept" exact "$R/etc/group" "media_rw:x:1023:bin"
	want "this entry's groups: its own and inet" has "$RIG/log" "chpst -u :9999:9999:3003"
	want "passwd+ given the old file's owner, as shadow's tools" exact "$RIG/log" "chown $(/usr/bin/stat -c %u:%g "$R/etc/passwd") $R/etc/passwd+"
	want "and its mode" exact "$RIG/log" "chmod $(/usr/bin/stat -c %a "$R/etc/passwd") $R/etc/passwd+"
	want "its label etc's: none set" hasnt "$RIG/log" "setfattr -n security.selinux -v u:object_r:media_rw_data_file:s0 $R/etc/passwd+"
	want "and renamed over the old" exact "$RIG/log" "mv -f $R/etc/passwd+ $R/etc/passwd"
	want "etc/group the same way" exact "$RIG/log" "mv -f $R/etc/group+ $R/etc/group"
	want "etc/group first" [ "$(/usr/bin/grep '^mv -f ' "$RIG/log" | /usr/bin/head -n 1)" = "mv -f $R/etc/group+ $R/etc/group" ]
	want "under both locks" [ "$(/usr/bin/grep -c "^ln $R/etc/passwd\.[0-9]* $R/etc/passwd\.lock\$\|^ln $R/etc/group\.[0-9]* $R/etc/group\.lock\$" "$RIG/log")" = 2 ]
	want "no lock left" nolock
	want "nothing beside the files left" nobeside
	: > "$RIG/log"
	door init 0 nobody -c true
	want "a second entry: exit 0, got $rc" [ "$rc" = 0 ]
	want "the same groups, now from etc/group" has "$RIG/log" "chpst -u :9999:9999:3003"
	want "nothing written again" [ "$(lines "$RIG/log" 'mv ')" = 0 ]
	want "one line of it" [ "$(/usr/bin/grep -c '^nobody:' "$R/etc/passwd")" = 1 ]
	door init 0 9999 -c true
	want "by its number: listed, nothing written" [ "$(lines "$RIG/log" 'mv ')" = 0 ]
	# a number Android has no name for: the number is its name
	door init 0 4321 -c true
	want "a nameless number: entered, exit $rc" [ "$rc" = 0 ]
	want "its line, the number its name" exact "$R/etc/passwd" "4321:x:4321:4321::$R/home/4321:"
	want "its own group" exact "$R/etc/group" "4321:x:4321:"
	want "and inet" exact "$R/etc/group" "inet:x:3003:bin,system,shell,nobody,4321"
	# a line the door can't take still holds the name: nothing added twice
	/usr/bin/sed -i "s|^nobody:x:9999:9999::$R/home/nobody:\$|nobody:x:9999:9999::home/nobody:|" "$R/etc/passwd"
	want "the rig broke nobody's line" exact "$R/etc/passwd" "nobody:x:9999:9999::home/nobody:"
	: > "$RIG/log"
	door init 0 nobody -c true
	want "a broken line: entered by the fallback" has "$RIG/log" "chpst -u :9999:9999:3003"
	want "no second line of it" [ "$(/usr/bin/grep -c '^nobody:' "$R/etc/passwd")" = 1 ]
	want "no second group of it" [ "$(/usr/bin/grep -c '^nobody:' "$R/etc/group")" = 1 ]
	want "inet names it once" exact "$R/etc/group" "inet:x:3003:bin,system,shell,nobody,4321"
	want "neither file written" [ "$(lines "$RIG/log" 'mv ')" = 0 ]
	# the guide shows the lines and writes nothing
	/usr/bin/cp "$R/etc/passwd" "$RIG/passwd.was"
	: > "$RIG/log"
	door app 2000 --guide 5555
	want "the guide: exit 0, got $rc" [ "$rc" = 0 ]
	want "it shows the line" has "$RIG/err" "5555:x:5555:5555::$R/home/5555:"
	want "and writes nothing" /usr/bin/cmp -s "$R/etc/passwd" "$RIG/passwd.was"
	want "nor takes a lock" [ "$(acted)" = 0 ]
fi

# 36. The users' files under a lock or a fault: the entry goes on and says so,
# both files stay as they were, and nothing of this entry's is left, no lock,
# no file beside; a lock whose process runs no more is taken away; a rename
# that fails after etc/group's is mended at the next entry, nothing twice; a
# link in place of a file is left as it is, and a missing file stays missing.
if run_case 36; then
	/usr/bin/cp "$R/etc/passwd" "$RIG/passwd.was"
	/usr/bin/cp "$R/etc/group" "$RIG/group.was"
	same() { /usr/bin/cmp -s "$R/etc/passwd" "$RIG/passwd.was" && /usr/bin/cmp -s "$R/etc/group" "$RIG/group.was"; }
	/usr/bin/mkdir -p "$RIG/proc/777"
	# shadow's own form: the pid and a zero byte
	printf '777\0' > "$R/etc/passwd.lock"
	door init 0 nobody -c true
	want "a lock another holds: still entered, exit $rc" [ "$rc" = 0 ]
	want "said" has "$RIG/err" "$R/etc/passwd is locked by another; its next entry tries again"
	want "both files as they were" same
	want "five tries, a second apart" [ "$(lines "$RIG/log" 'sleep 1')" = 4 ]
	want "the other's lock left as it was" [ "$(/usr/bin/tr -d '\0' < "$R/etc/passwd.lock")" = 777 ]
	want "nothing of this entry's left" nobeside passwd.lock
	/usr/bin/mv "$R/etc/passwd.lock" "$R/etc/group.lock"
	door init 0 nobody -c true
	want "etc/group's lock held: entered, exit $rc" [ "$rc" = 0 ]
	want "said" has "$RIG/err" "$R/etc/group is locked by another"
	want "etc/passwd's lock let go again" [ ! -e "$R/etc/passwd.lock" ]
	want "both as they were" same
	/usr/bin/rm "$R/etc/group.lock"
	# a lock left over: its process runs no more
	echo 778 > "$R/etc/passwd.lock"
	door init 0 nobody -c true
	want "a lock left over: taken away, the line written" exact "$R/etc/passwd" "nobody:x:9999:9999::$R/home/nobody:"
	want "no lock left" nolock
	/usr/bin/cp "$RIG/passwd.was" "$R/etc/passwd"
	/usr/bin/cp "$RIG/group.was" "$R/etc/group"
	# each step failing in turn, the home there already
	for fault in fail-ln fail-chown-users fail-mv; do
		: > "$RIG/$fault"
		: > "$RIG/log"
		door init 0 nobody -c true
		# a refused ln with no lock there costs no wait
		[ "$fault" != fail-ln ] || want "fail-ln: no wait" [ "$(lines "$RIG/log" 'sleep ')" = 0 ]
		want "$fault: entered, exit $rc" [ "$rc" = 0 ]
		want "$fault: said" has "$RIG/err" "nobody's lines are not in"
		want "$fault: both files as they were" same
		want "$fault: no lock left" nolock
		want "$fault: nothing beside left" nobeside
		/usr/bin/rm "$RIG/$fault"
	done
	# the write itself failing: a folder where etc/group+ would be
	/usr/bin/mkdir "$R/etc/group+"
	door init 0 nobody -c true
	want "a write that fails: entered, exit $rc" [ "$rc" = 0 ]
	want "said" has "$RIG/err" "$R/etc/group could not be written anew"
	want "both as they were" same
	want "no lock left" nolock
	/usr/bin/rmdir "$R/etc/group+"
	# etc/group renamed, etc/passwd's rename failing: the next entry adds the rest, nothing twice
	: > "$RIG/fail-mv-passwd"
	door init 0 nobody -c true
	want "half written: entered, exit $rc" [ "$rc" = 0 ]
	want "etc/group has it" exact "$R/etc/group" "nobody:x:9999:"
	want "etc/passwd has it not" [ "$(/usr/bin/grep -c '^nobody:' "$R/etc/passwd")" = 0 ]
	want "nothing beside left" nobeside
	/usr/bin/rm "$RIG/fail-mv-passwd"
	door init 0 nobody -c true
	want "the next entry: its line" exact "$R/etc/passwd" "nobody:x:9999:9999::$R/home/nobody:"
	want "its group once" [ "$(/usr/bin/grep -c '^nobody:' "$R/etc/group")" = 1 ]
	want "inet names it once" exact "$R/etc/group" "inet:x:3003:bin,system,shell,nobody"
	# a link in place of etc/group: nothing written through it, nothing said without --verbose
	/usr/bin/cp "$RIG/passwd.was" "$R/etc/passwd"
	/usr/bin/mv "$R/etc/group" "$RIG/group.elsewhere"
	/usr/bin/cp "$RIG/group.elsewhere" "$RIG/group.elsewhere.was"
	/usr/bin/ln -s "$RIG/group.elsewhere" "$R/etc/group"
	door init 0 nobody -c true
	want "a link: entered, exit $rc" [ "$rc" = 0 ]
	want "the link left a link" [ -L "$R/etc/group" ]
	want "what it leads to as it was" /usr/bin/cmp -s "$RIG/group.elsewhere" "$RIG/group.elsewhere.was"
	want "etc/passwd as it was" /usr/bin/cmp -s "$R/etc/passwd" "$RIG/passwd.was"
	want "nothing said" hasnt "$RIG/err" "lines are not"
	# no etc/passwd: the installer's to write, so none is made
	/usr/bin/rm "$R/etc/group" "$R/etc/passwd"
	door init 0 nobody -c true
	want "no etc/passwd: entered, exit $rc" [ "$rc" = 0 ]
	want "and none made" [ ! -e "$R/etc/passwd" ]
fi

# 37. The place su keeps: --dir enters a folder as the user once its home is
# there, and only when it is the same folder by device and inode, read by
# the door in its caller's view or handed as --dir-id; else the session stays
# home and says so. A full path alone; a caller's own ENTER_DIR, the stale
# one door() hands every entry, is never read.
if run_case 37; then
	/usr/bin/mkdir -p "$RIG/somewhere"
	sid=$(/usr/bin/stat -c %d:%i "$RIG/somewhere")
	door app 0 --dir "$RIG/somewhere" bin -c true
	want "--dir: exit 0, got $rc" [ "$rc" = 0 ]
	want "the session starts there" [ "$(/usr/bin/cat "$RIG/final.pwd")" = "$RIG/somewhere" ]
	want "the folder read in the caller's view, handed on" has "$RIG/log" "--dir $RIG/somewhere --dir-id $sid"
	want "no name of the door's in the session" hasnt "$RIG/final.env" "ENTER_"
	door init 0 --dir "$RIG/somewhere" --dir-id 1:2 bin -c true
	want "another folder by the same path: still entered, exit $rc" [ "$rc" = 0 ]
	want "in its home" [ "$(/usr/bin/cat "$RIG/final.pwd")" = "$R/home/bin" ]
	want "said" has "$RIG/err" "$RIG/somewhere is another folder in this session's view than where su was typed"
	door init 0 --dir "$RIG/nowhere" bin -c true
	want "a folder that is not there: still entered, exit $rc" [ "$rc" = 0 ]
	want "in its home, too" [ "$(/usr/bin/cat "$RIG/final.pwd")" = "$R/home/bin" ]
	want "said" has "$RIG/err" "$RIG/nowhere can't be read here: the session starts in its home"
	door init 0 --dir relative/x bin -c true
	want "a relative folder: exit 1, got $rc" [ "$rc" = 1 ]
	want "said" has "$RIG/err" "--dir takes a full path"
	door init 0 --dir "$RIG/somewhere" --dir-id 1:2:3 bin -c true
	want "--dir-id no DEV:INO: exit 1, got $rc" [ "$rc" = 1 ]
	door init 0 bin --dir
	want "--dir alone: exit 1, got $rc" [ "$rc" = 1 ]
	door init 0 bin -c true
	want "no --dir: home, whatever the caller's variables hold" [ "$(/usr/bin/cat "$RIG/final.pwd")" = "$R/home/bin" ]
	door app 2000 --guide --dir "$RIG/somewhere" bin
	want "the guide names the folder" has "$RIG/err" "the session starts in $RIG/somewhere, when bin may enter it and it is the same folder, $sid"
fi

# 39. Android's own variables from zygote's environment: zygote64 by the first
# word of its command line, counted only as root's child of init, since any
# app can give itself the name; two of one name are no source, zygote, the
# 32-bit one, stands in when no zygote64 runs, and init's file gives PATH when
# none is; a zygote that ends while it is read gives nothing; no socket of its.
if run_case 39; then
	env39() { door init 0 -c 'echo "${ANDROID_ROOT-none}"'; }
	env39
	want "zygote64's own value, not init's: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /system ]
	want "silent" [ ! -s "$RIG/err" ]
	want "zygote64's PATH, not init's" has "$RIG/final.env" ":/product/bin:/system/bin"
	want "found by pidof, both names at once" has "$RIG/log" "pidof zygote64 zygote"
	# a pidof that can't run: every process read, the same zygote found
	: > "$RIG/fail-pidof"
	env39
	/usr/bin/rm "$RIG/fail-pidof"
	want "pidof gone: zygote64 found all the same, $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /system ]
	want "and nothing said" [ ! -s "$RIG/err" ]
	# a pidof that finds none while zygote64 runs: every process read
	: > "$RIG/miss-pidof"
	env39
	/usr/bin/rm "$RIG/miss-pidof"
	want "pidof misses: zygote64 found all the same, $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /system ]
	want "and nothing said" [ ! -s "$RIG/err" ]
	# a pidof whose answers hold no zygote by the check: every process read
	: > "$RIG/wrong-pidof"
	env39
	/usr/bin/rm "$RIG/wrong-pidof"
	want "pidof answers init alone: zygote64 found all the same, $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /system ]
	want "and nothing said" [ ! -s "$RIG/err" ]
	want "no socket of zygote's" hasnt "$RIG/final.env" "ANDROID_SOCKET"
	printf '%s\n' 'android ANDROID_SOCKET_zygote' >> "$R/etc/enter.conf"
	env39
	want "no socket of zygote's, though enter.conf's android names it" hasnt "$RIG/final.env" "ANDROID_SOCKET"
	/usr/bin/sed -i '/^android ANDROID_SOCKET_zygote$/d' "$R/etc/enter.conf"
	# an app's process that named itself zygote64, before the real one in the scan
	zygote 650 zygote64 '10123 10123 10123 10123' 1 'PATH=/evil/bin\0ANDROID_ROOT=/evil\0'
	# a root process that named itself so, its real number an app's
	zygote 651 zygote64 '10123 0 0 0' 1 'PATH=/evil/bin\0ANDROID_ROOT=/evil\0'
	# zygote's own child, not yet made an app: root's, its parent zygote
	zygote 652 zygote64 '0 0 0 0' 700 'PATH=/evil/bin\0ANDROID_ROOT=/evil\0'
	# a kernel thread: an empty command line
	/usr/bin/mkdir -p "$RIG/proc/653"; : > "$RIG/proc/653/cmdline"
	env39
	want "an app's, a root process's with an app's number, or zygote's child is no zygote: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /system ]
	want "nothing of theirs" hasnt "$RIG/final.env" "/evil"
	want "and nothing said" [ ! -s "$RIG/err" ]
	# two of root's, each init's child
	zygote 660 zygote64 '0 0 0 0' 1 'PATH=/two/bin\0ANDROID_ROOT=/two\0'
	env39
	want "two zygote64: exit 0, got $rc" [ "$rc" = 0 ]
	want "two zygote64: init's file alone, $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /init-root ]
	want "init's PATH" has "$RIG/final.env" ":/init/bin:/system/bin"
	want "nothing of either" hasnt "$RIG/final.env" "BOOTCLASSPATH"
	want "said" has "$RIG/err" "zygote's environment could not be read"
	/usr/bin/rm -r "$RIG/proc/660"
	# the 32-bit one beside zygote64, then alone
	zygote 710 zygote '0 0 0 0' 1 'PATH=/thirty-two/bin\0ANDROID_ROOT=/thirty-two\0'
	env39
	want "zygote64 before zygote: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /system ]
	/usr/bin/rm -r "$RIG/proc/700"
	env39
	want "zygote when no zygote64 runs: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /thirty-two ]
	want "its PATH" has "$RIG/final.env" ":/thirty-two/bin"
	want "and nothing said" [ ! -s "$RIG/err" ]
	# none: init's file, its PATH, said
	/usr/bin/rm -r "$RIG/proc/710"
	env39
	want "no zygote: exit 0, got $rc" [ "$rc" = 0 ]
	want "init's PATH, not Android's default" has "$RIG/final.env" ":/init/bin:/system/bin"
	want "said" has "$RIG/err" "zygote's environment could not be read"
	want "and nothing of PATH" hasnt "$RIG/err" "PATH could not be read"
	# a zygote64 that ends while it is read and leaves its number to an app's process
	zygote 700 zygote64 '0 0 0 0' 1 ''
	/usr/bin/rm "$RIG/proc/700/environ"; /usr/bin/mkfifo "$RIG/proc/700/environ"
	(
		/usr/bin/timeout 30 /bin/sh -c '{ printf "PATH=/gone/bin\0ANDROID_ROOT=/gone\0BOOTCLASSPATH=/gone.jar\0"; printf "Name:\tmain\nPPid:\t1\nUid:\t10123\t10123\t10123\t10123\n" > "$1/status"; } > "$1/environ"' sh "$RIG/proc/700"
	) &
	wpid=$!
	env39
	wait "$wpid"
	want "taken back: init's file alone, $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /init-root ]
	want "nothing of it" hasnt "$RIG/final.env" "/gone"
	want "init's PATH" has "$RIG/final.env" ":/init/bin:/system/bin"
	want "said" has "$RIG/err" "zygote's environment could not be read"
fi

# 40. The drop read back: a chpst that keeps root, or adds a group of root's,
# ends the entry before anything of the user's runs; the plain drop goes on.
if run_case 40; then
	door init 0 -c 'echo ran > '"$RIG"'/ran40'
	want "the plain drop: exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "the plain drop: the command ran" [ -e "$RIG/ran40" ]
	/usr/bin/rm -f "$RIG/ran40"
	: > "$RIG/mutant-chpst-keeps-root"
	door init 0 -c 'echo ran > '"$RIG"'/ran40'
	want "a chpst that keeps root: exit 1, got $rc" [ "$rc" = 1 ]
	want "a chpst that keeps root: said" has "$RIG/err" "did not drop as the door asked"
	want "a chpst that keeps root: the command did not run" [ ! -e "$RIG/ran40" ]
	/usr/bin/rm -f "$RIG/mutant-chpst-keeps-root"
	: > "$RIG/mutant-chpst-adds-group"
	door init 0 -c 'echo ran > '"$RIG"'/ran40'
	want "a chpst that adds a group: exit 1, got $rc" [ "$rc" = 1 ]
	want "a chpst that adds a group: said" has "$RIG/err" "groups 2 3003 1023 1007"
	want "a chpst that adds a group: the command did not run" [ ! -e "$RIG/ran40" ]
	/usr/bin/rm -f "$RIG/mutant-chpst-adds-group"
fi

# 41. The door reached through a link under another name, in another folder,
# absolute or relative: it finds its root by its own real path.
if run_case 41; then
	/usr/bin/mkdir -p "$RIG/elsewhere"
	/usr/bin/ln -s "$R/usr/bin/enter" "$RIG/elsewhere/e"
	DOORPATH=$RIG/elsewhere/e door app 0 -c 'echo "$USER $HOME"'
	want "by a link elsewhere: exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "the default user, its home under the real root" [ "$(/usr/bin/cat "$RIG/out")" = "bin $R/home/bin" ]
	want "its part in init's view started by its real path" has "$RIG/log" "$BBX sh $R/usr/bin/enter --in-init"
	/usr/bin/ln -s ../root/usr/bin/enter "$RIG/elsewhere/rel"
	DOORPATH=$RIG/elsewhere/rel door init 0 root -c 'echo "$USER $HOME"'
	want "by a relative link: exit 0, got $rc" [ "$rc" = 0 ]
	want "root, its home under the real root" [ "$(/usr/bin/cat "$RIG/out")" = "root $R/root" ]
fi

# 42. TMPDIR: the tree's own tmp unless etc/environment names another; none
# when the tree has no tmp.
if run_case 42; then
	printf '%s\n' "TMPDIR=$RIG/t" >> "$R/etc/environment"
	door init 0 -c 'echo "$TMPDIR"'
	want "etc/environment wins: exit 0, got $rc" [ "$rc" = 0 ]
	want "its value" [ "$(/usr/bin/cat "$RIG/out")" = "$RIG/t" ]
	/usr/bin/sed -i '/^TMPDIR=/d' "$R/etc/environment"
	/usr/bin/rmdir "$R/tmp"
	door init 0 -c 'echo "${TMPDIR-unset}"'
	want "no tmp, no TMPDIR" [ "$(/usr/bin/cat "$RIG/out")" = unset ]
fi

if [ -n "${RIG_KEEP:-}" ]; then echo "kept: $RIG"; else case $RIG in /tmp/enter-rig.[0-9]*) /usr/bin/rm -rf "$RIG" ;; esac; fi
echo "enter-rig: $pass passed, $fail failed, under $SH_FORM, $(/usr/bin/date '+%F %T')"
[ "$pass" -gt 0 ] || { echo "no check ran: no case is called '$only'"; exit 2; }
[ "$fail" = 0 ]
