#!/bin/bash
# su-rig.sh: andrux's su, tree/usr/bin/su, on a Linux machine, never a phone.
# A copy of tree/ under /tmp whose /system/bin and /proc name a scratch
# folder: who calls is the rig's /proc/self/status, and whether sshd listens
# its /proc/net/tcp6; the door is a stand-in that writes the words it was
# handed and the folder it stands in; ssh, usr/bin/ssh, is a stand-in that
# writes its words and ends with $RIG/ssh.rc's code. The remote line su hands
# ssh is run by the rig's sh, as a user's shell would, with a stand-in
# shell. Nothing connects anywhere, and nothing here is root.
#
# What it can't show: a phone's own sh, which reads the file with sh -n.
#
# Run in a capped scope, as the other rigs:
#   systemd-run --user --scope -q -p TasksMax=300 -p MemoryMax=1G timeout 300 bash test/su-rig.sh
# One case alone: add its number. Under another shell than bash: RIG_SH, its
# full path, as RIG_SH=/usr/bin/mksh, which runs su itself.
set -u
PATH=/usr/bin
export PATH
case $(/usr/bin/cat /proc/self/cgroup) in
*run-*.scope*) ;;
*) echo "not inside a systemd scope with a task cap: start it by the line in this file's head; nothing ran"; exit 2 ;;
esac
HERE=$(cd "$(/usr/bin/dirname "$0")/.." && pwd -P)
TREE=${RIG_TREE:-$HERE/tree}
RIG=/tmp/su-rig.$$
only=${1:-all}
SH_FORM=${RIG_SH:-/bin/bash}
case $SH_FORM in
/*[!A-Za-z0-9._/-]*|[!/]*) echo "RIG_SH takes a full path of plain characters, and '$SH_FORM' is none: nothing ran"; exit 2 ;;
esac
[ -f "$SH_FORM" ] && [ -x "$SH_FORM" ] || { echo "the rig's shell, $SH_FORM, is not there or can't be run: nothing ran"; exit 2; }
pass=0
fail=0

ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL case $case_n: $*"; }
want() { # want <what> <condition...>
	local what=$1; shift
	if "$@"; then ok; else bad "$what"; fi
}
has() { /usr/bin/grep -qF -- "$2" "$1"; }
hasnt() { ! /usr/bin/grep -qF -- "$2" "$1"; }
exact() { /usr/bin/grep -qxF -- "$2" "$1"; }

standin() { # standin <path> <body>
	printf '%s\n' '#!/bin/bash' "RIG=$RIG" "$2" > "$1"
	/usr/bin/chmod 755 "$1"
}

fresh() {
	case $RIG in /tmp/su-rig.[0-9]*) ;; *) echo "the rig's folder has no name of its own: $RIG"; exit 2 ;; esac
	/usr/bin/rm -rf "$RIG"
	/usr/bin/mkdir -p "$RIG/bin" "$RIG/sshbin" "$RIG/proc/self" "$RIG/proc/net" "$RIG/work/a b" "$RIG/home2"
	/usr/bin/cp -R "$TREE" "$RIG/root"
	local f
	for f in usr/bin/su usr/lib/andrux/users.sh; do
		/usr/bin/sed -i -e "s|^#!/data/andrux/usr/bin/busybox sh|#!$RIG/root/usr/bin/busybox sh|" -e "s|/system/bin|$RIG/bin|g" -e "s|/proc/|$RIG/proc/|g" "$RIG/root/$f"
	done
	R=$RIG/root
	BBX=$R/usr/bin/busybox
	# the base's busybox: each applet handed to the stand-in of its name
	standin "$BBX" 'a=$1; shift; exec "$RIG/bin/$a" "$@"'
	# the users as the installer writes them, and one the door added since
	printf '%s\n' "root:x:0:0::$R/root:" "bin:x:2:2::$R/home/bin:" "system:x:1000:1000::$R/home/system:" "shell:x:2000:2000::$R/home/shell:" "nobody:x:9999:9999::$R/home/nobody:" > "$R/etc/passwd"
	standin "$RIG/bin/sh" "exec $SH_FORM \"\$@\""
	standin "$RIG/bin/stat" '[ ! -e "$RIG/stat-fails" ] || exit 1; exec /usr/bin/stat "$@"'
	# the door: its words, one a line, and where it was started
	printf '%s\n' '#!/bin/sh' "for a in \"\$@\"; do echo \"\$a\"; done > $RIG/door.args" "pwd > $RIG/door.pwd" 'exit 0' > "$R/usr/sbin/enter"
	/usr/bin/chmod 755 "$R/usr/sbin/enter"
	# ssh: its words, one a line, so any call of it shows; on PATH too, which
	# su never uses
	standin "$R/usr/bin/ssh" 'for a in "$@"; do echo "$a"; done >> "$RIG/ssh.args"; exit $(cat "$RIG/ssh.rc" 2>/dev/null || echo 0)'
	standin "$RIG/sshbin/ssh" 'echo PATH > "$RIG/ssh.path"; exit 0'
	# the user's shell, by SHELL: its words and the folder it starts in
	standin "$RIG/bin/usershell" 'pwd > "$RIG/shell.pwd"; for a in "$@"; do echo "$a"; done > "$RIG/shell.args"; exit 0'
}

# sshd listening on port 22, on IPv6's any address, as the kernel's table
# shows it; or nothing listening there.
listen() {
	printf '%s\n' '  sl  local_address                         remote_address                        st' \
		'   0: 00000000000000000000000000000000:0016 00000000000000000000000000000000:0000 0A' > "$RIG/proc/net/tcp6"
}
# The remote line su handed ssh, its last word, run by the rig's sh in the
# home sshd would start it in, with SHELL the stand-in.
remote() {
	local line
	line=$(/usr/bin/tail -n 1 "$RIG/ssh.args")
	/usr/bin/rm -f "$RIG/shell.pwd" "$RIG/shell.args"
	( cd "$RIG/home2" && HOME=$RIG/home2 SHELL=$RIG/bin/usershell "$SH_FORM" -c "$line" ) > /dev/null 2>&1
}

# su, typed in $RIG/work, or the folder $SU_IN names, by uid $1.
su_as() { # su_as <uid> <words...>
	local uid=$1
	shift
	printf 'Name:\tsh\nUid:\t%s\t%s\t%s\t%s\n' "$uid" "$uid" "$uid" "$uid" > "$RIG/proc/self/status"
	/usr/bin/rm -f "$RIG/ssh.args" "$RIG/door.args" "$RIG/door.pwd"
	(
		cd "${SU_IN:-$RIG/work}" || exit 99
		/usr/bin/env -i PATH="${SU_PATH:-$RIG/sshbin:$RIG/bin:/usr/bin}" HOME=/caller ${SU_ENV:-} "$SH_FORM" "$R/usr/bin/su" "$@"
		exit $?
	) > "$RIG/out" 2> "$RIG/err" < /dev/null
	rc=$?
}

run_case() {
	case_n=$1
	[ "$only" = all ] || [ "$only" = "$case_n" ] || return 1
	fresh
	return 0
}

# 1. Typed by a user: through sshd, ssh USER@127.0.0.1 by its own path, the
# door never; with nothing listening on port 22, refused and said, with how
# root starts it.
if run_case 1; then
	su_as 2 shell
	want "nothing listening: exit 125, got $rc" [ "$rc" = 125 ]
	want "said, with sshd's path" has "$RIG/err" "as uid 2, su goes through sshd, and nothing listens on port 22: root starts it with $R/usr/sbin/enter root -c $R/usr/lib/andrux/sshd-start; nothing was run"
	want "no ssh, no door" [ ! -e "$RIG/ssh.args" ] && [ ! -e "$RIG/door.args" ]
	listen
	su_as 2 - shell
	want "su -: exit 0, got $rc" [ "$rc" = 0 ]
	want "su -: sshd's own login shell" [ "$(/usr/bin/cat "$RIG/ssh.args")" = "$(printf '%s\n' -t shell@127.0.0.1)" ]
	want "no door, no ssh from PATH" [ ! -e "$RIG/door.args" ] && [ ! -e "$RIG/ssh.path" ]
	su_as 2 - shell -c 'id -u'
	want "su - -c: the command as the user's shell takes it" [ "$(/usr/bin/cat "$RIG/ssh.args")" = "$(printf '%s\n' shell@127.0.0.1 'id -u')" ]
	su_as 2000
	want "no user named: root" has "$RIG/ssh.args" "root@127.0.0.1"
	echo 7 > "$RIG/ssh.rc"
	su_as 2 - bin -c false
	want "ssh's exit code is su's: 7, got $rc" [ "$rc" = 7 ]
	/usr/bin/rm -f "$RIG/ssh.rc"
fi

# 2. Without -, the folder su was typed in, when it is that folder where the
# user's shell starts, by its device and inode; else the home. The command
# reaches the user's shell whole.
if run_case 2; then
	listen
	SU_IN="$RIG/work/a b" su_as 2 shell
	want "an interactive shell: exit 0, got $rc" [ "$rc" = 0 ]
	want "a terminal asked" exact "$RIG/ssh.args" -t
	remote
	want "the folder kept" [ "$(/usr/bin/cat "$RIG/shell.pwd" 2>/dev/null)" = "$RIG/work/a b" ]
	want "the user's shell, interactive" [ "$(/usr/bin/cat "$RIG/shell.args" 2>/dev/null)" = -i ]
	SU_IN="$RIG/work/a b" su_as 2 shell -c "echo 'it''s'"
	remote
	want "with -c: the folder kept" [ "$(/usr/bin/cat "$RIG/shell.pwd" 2>/dev/null)" = "$RIG/work/a b" ]
	want "the command whole, by the user's shell" [ "$(/usr/bin/cat "$RIG/shell.args" 2>/dev/null)" = "$(printf '%s\n' -c "echo 'it''s'")" ]
	SU_IN="$RIG/work/a b" su_as 2 shell
	/usr/bin/mv "$RIG/work/a b" "$RIG/work/gone"; /usr/bin/mkdir "$RIG/work/a b"
	remote
	want "another folder by the same path: the home" [ "$(/usr/bin/cat "$RIG/shell.pwd" 2>/dev/null)" = "$RIG/home2" ]
fi

# 3. --guide prints the line and runs nothing, sshd listening or not; no ssh
# program: refused.
if run_case 3; then
	su_as 2 --guide - shell
	want "--guide: exit 0, got $rc" [ "$rc" = 0 ]
	want "--guide: the ssh line" exact "$RIG/out" "$R/usr/bin/ssh -t shell@127.0.0.1"
	want "--guide: no ssh run" [ ! -e "$RIG/ssh.args" ]
	listen
	/usr/bin/rm "$R/usr/bin/ssh"
	su_as 2 shell
	want "no ssh: exit 125, got $rc" [ "$rc" = 125 ]
	want "no ssh: said" has "$RIG/err" "and $R/usr/bin/ssh is not there"
fi

# 5. What su refuses before it looks at who calls: a word it doesn't know,
# two users, -c with nothing, a name or number it can't take; by root too.
if run_case 5; then
	for w in '-x' 'a b' '.x' '-' '012' '1x' 'a/b'; do
		if [ "$w" = 'a b' ]; then su_as 0 a b; elif [ "$w" = - ]; then su_as 0 - -c; else su_as 0 "$w"; fi
		want "refused: '$w', exit $rc" [ "$rc" = 125 ]
		want "no door: '$w'" [ ! -e "$RIG/door.args" ]
		want "not the refusal of a user: '$w'" hasnt "$RIG/err" "OpenSSH"
	done
	su_as 2 -h
	want "-h: exit 0" [ "$rc" = 0 ]
	want "-h: its usage" has "$RIG/out" "usage: su [--guide] [-] [USER] [-c COMMAND ...]"
fi

# 6. Typed by root: the door itself, by Android's own sh, with --dir unless
# a dash; no ssh.
if run_case 6; then
	su_as 0 nobody -c id -u
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "the door's words" [ "$(/usr/bin/tr '\n' ' ' < "$RIG/door.args")" = "--dir $RIG/work nobody -c id -u " ]
	want "no ssh" [ ! -e "$RIG/ssh.args" ]
	su_as 0 - nobody
	want "a dash: no --dir" [ "$(/usr/bin/tr '\n' ' ' < "$RIG/door.args")" = "nobody " ]
	su_as 0
	want "no user: root, here" [ "$(/usr/bin/tr '\n' ' ' < "$RIG/door.args")" = "--dir $RIG/work root " ]
	su_as 0 4321 -c true
	want "a number no line holds: the door's to take, root may" [ "$(/usr/bin/tr '\n' ' ' < "$RIG/door.args")" = "--dir $RIG/work 4321 -c true " ]
fi

# 7. --guide by root: the door's line, quoted as a shell takes it, and
# nothing run.
if run_case 7; then
	su_as 0 --guide - bin
	want "root's line" [ "$(/usr/bin/cat "$RIG/out")" = "$R/usr/sbin/enter bin" ]
	want "no door run" [ ! -e "$RIG/door.args" ]
	SU_IN="$RIG/work/a b" su_as 0 --guide shell -c "it's"
	want "a folder and a quote in a word" [ "$(/usr/bin/cat "$RIG/out")" = "$R/usr/sbin/enter --dir '$RIG/work/a b' shell -c 'it'\\''s'" ]
fi

if [ -n "${RIG_KEEP:-}" ]; then echo "kept: $RIG"; else case $RIG in /tmp/su-rig.[0-9]*) /usr/bin/rm -rf "$RIG" ;; esac; fi
echo "su-rig: $pass passed, $fail failed, under $SH_FORM, $(/usr/bin/date '+%F %T')"
[ "$pass" -gt 0 ] || { echo "no check ran: no case is called '$only'"; exit 2; }
[ "$fail" = 0 ]
