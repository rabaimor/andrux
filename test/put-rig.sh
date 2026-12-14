#!/bin/bash
# put-rig.sh: andrux-put's own logic, on a Linux machine, never a phone. A
# copy of tree/ under /tmp whose /system/bin names a folder of stand-ins:
# nothing here is root. chown and chcon write what they were handed beside
# the file, in meta/, and stat reads it back from there, so the rig sees the
# owner and label a phone's would; mode, kind and bytes are the real ones.
# Each stand-in writes the line it was handed into a log, which the cases read.
#
# What it can't show: the kernel's answer to chown, chcon and the rename.
# Run inside a scope that caps its tasks and memory:
#   systemd-run --user --scope -q -p TasksMax=300 -p MemoryMax=1G timeout 600 bash test/put-rig.sh
# One case alone: add its number. Under another shell than bash: RIG_SH, its
# full path, as RIG_SH=/usr/bin/mksh bash test/put-rig.sh
set -u
PATH=/usr/bin
export PATH
case $(/usr/bin/cat /proc/self/cgroup) in
*run-*.scope*) ;;
*) echo "not inside a systemd scope with a task cap: start it by the line in this file's head; nothing ran"; exit 2 ;;
esac
HERE=$(cd "$(/usr/bin/dirname "$0")/.." && pwd -P)
TREE=${RIG_TREE:-$HERE/tree}
RIG=/tmp/put-rig.$$
only=${1:-all}
SH_FORM=${RIG_SH:-/bin/bash}
case $SH_FORM in
/*[!A-Za-z0-9._/-]*|[!/]*) echo "RIG_SH takes a full path of plain characters, and '$SH_FORM' is none: nothing ran"; exit 2 ;;
esac
[ -f "$SH_FORM" ] && [ -x "$SH_FORM" ] || { echo "the rig's shell, $SH_FORM, is not there or can't be run: nothing ran"; exit 2; }
pass=0
fail=0
DATA=u:object_r:media_rw_data_file:s0

ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL case $case_n: $*"; }
want() { # want <what> <condition...>
	local what=$1
	shift
	if "$@"; then ok; else bad "$what"; fi
}
has() { /usr/bin/grep -qF -- "$2" "$1"; }
hasnt() { ! /usr/bin/grep -qF -- "$2" "$1"; }
lines() { /usr/bin/grep -cF -- "$2" "$1"; }

standin() { # standin <name> <body>
	printf '%s\n' '#!/bin/bash' 'RIG=${0%/bin/*}' 'key() { k=${1//\//%}; }' "$2" > "$RIG/bin/$1"
	/usr/bin/chmod 755 "$RIG/bin/$1"
}

fresh() {
	case $RIG in /tmp/put-rig.[0-9]*) ;; *) echo "the rig's folder has no name of its own: $RIG"; exit 2 ;; esac
	/usr/bin/rm -rf "$RIG"
	/usr/bin/mkdir -p "$RIG/bin" "$RIG/meta" "$RIG/his"
	/usr/bin/cp -R "$TREE" "$RIG/root"
	R=$RIG/root
	/usr/bin/sed -i -e "s|/system/bin|$RIG/bin|g" "$R/usr/sbin/andrux-put"
	/usr/bin/chmod 755 "$R/usr/sbin/andrux-put"
	# the base's folders as the table has them, made by andrux-layout's lines
	/usr/bin/mkdir -p "$R/etc/andrux/conf/limits" "$R/etc/andrux/env" "$R/usr/bin" "$R/home/bin"
	/usr/bin/chmod 755 "$R/etc" "$R/etc/andrux" "$R/etc/andrux/conf" "$R/etc/andrux/conf/limits" "$R/etc/andrux/env"
	echo 0 > "$RIG/uid"
	# the user's files, wherever they are kept
	printf '%s\n' 077 > "$RIG/his/umask"
	printf '%s\n' en_US.UTF-8 > "$RIG/his/LANG"
	printf '%s\n' /system/bin/sh > "$RIG/his/shell"
	printf '%s\n' 500 > "$RIG/his/processes"
	: > "$RIG/log"
	standin id 'case "$*" in "-u") read -r u < "$RIG/uid"; echo "$u" ;; *) echo "id stand-in: other words than -u: $*" >&2; exit 97 ;; esac'
	standin chown 'echo "chown $*" >> "$RIG/log"; [ ! -e "$RIG/fail-chown" ] || exit 1
[ $# = 2 ] || { echo "chown stand-in: two words, and $# came" >&2; exit 97; }
key "$2"; echo "${1%%:*} ${1#*:}" > "$RIG/meta/$k.own"'
	standin chcon 'echo "chcon $*" >> "$RIG/log"; [ ! -e "$RIG/fail-chcon" ] || exit 1
[ $# = 2 ] || { echo "chcon stand-in: two words, and $# came" >&2; exit 97; }
# noop-chcon: a kernel that answers yes and sets another label
key "$2"; if [ -e "$RIG/noop-chcon" ]; then echo u:object_r:other:s0 > "$RIG/meta/$k.label"; else echo "$1" > "$RIG/meta/$k.label"; fi'
	standin chmod 'echo "chmod $*" >> "$RIG/log"; [ ! -e "$RIG/fail-chmod" ] || exit 1; exec /usr/bin/chmod "$@"'
	standin mv 'echo "mv $*" >> "$RIG/log"; [ ! -e "$RIG/fail-mv" ] || exit 1
[ "$1" = -f ] && [ $# = 3 ] || { echo "mv stand-in: other words than -f A B" >&2; exit 97; }
/usr/bin/mv -f "$2" "$3" || exit $?
key "$2"; a=$k; key "$3"; b=$k
/usr/bin/rm -f "$RIG/meta/$b.own" "$RIG/meta/$b.label"
[ ! -e "$RIG/meta/$a.own" ] || /usr/bin/mv "$RIG/meta/$a.own" "$RIG/meta/$b.own"
[ ! -e "$RIG/meta/$a.label" ] || /usr/bin/mv "$RIG/meta/$a.label" "$RIG/meta/$b.label"
exit 0'
	standin rm 'echo "rm $*" >> "$RIG/log"
for a in "$@"; do case $a in -*) ;; *) key "$a"; /usr/bin/rm -f "$RIG/meta/$k.own" "$RIG/meta/$k.label" ;; esac; done
exec /usr/bin/rm "$@"'
	standin cat 'echo "cat $*" >> "$RIG/log"; exec /usr/bin/cat "$@"'
	standin cmp 'exec /usr/bin/cmp "$@"'
	# stat as a phone would print it: owner and label from meta/, root and
	# the data label for a path nothing set them on
	standin stat '[ "$1 $2" = "-c %a %u %g %C %F" ] && [ $# = 3 ] || { echo "stat stand-in: other words: $*" >&2; exit 97; }
o=$(/usr/bin/stat -c "%a %F" "$3") || exit $?
key "$3"
own="0 0"; [ ! -r "$RIG/meta/$k.own" ] || read -r own < "$RIG/meta/$k.own"
lab=u:object_r:media_rw_data_file:s0; [ ! -r "$RIG/meta/$k.label" ] || read -r lab < "$RIG/meta/$k.label"
echo "${o%% *} $own $lab ${o#* }"'
}

run_case() {
	case_n=$1
	[ "$only" = all ] || [ "$only" = "$case_n" ] || return 1
	fresh
	return 0
}
puts() { # puts <words...>: andrux-put, by the rig's shell, from an empty environment
	( cd / && /usr/bin/env -i "$SH_FORM" "$R/usr/sbin/andrux-put" "$@" ) > "$RIG/out" 2> "$RIG/err" < /dev/null
	rc=$?
}
acted() { /usr/bin/grep -cE '^(chown|chcon|chmod|mv|cat|rm) ' "$RIG/log"; }
meta() { # meta <path>: owner, group and label as the stand-ins hold them
	local k=${1//\//%} own="0 0" lab=$DATA
	[ ! -r "$RIG/meta/$k.own" ] || read -r own < "$RIG/meta/$k.own"
	[ ! -r "$RIG/meta/$k.label" ] || read -r lab < "$RIG/meta/$k.label"
	echo "$(/usr/bin/stat -c %a "$1") $own $lab"
}
# refused <what> <its line>: exit 2, its words, nothing run, nothing left beside
refused() {
	want "$1: exit 2, got $rc" [ "$rc" = 2 ]
	want "$1: said: $2" has "$RIG/err" "$2"
	want "$1: nothing was put" has "$RIG/err" "nothing was put"
	want "$1: nothing run" [ "$(acted)" = 0 ]
	want "$1: nothing left beside" [ -z "$(/usr/bin/find "$R/etc" -name '.*.andrux-put')" ]
}

# 1. A value put into its place: the table's owner, mode and label, each line
# shown and run in order, the file beside it gone, its bytes his.
if run_case 1; then
	puts "$RIG/his/umask" etc/andrux/conf/umask
	want "exit 0, got $rc: $(/usr/bin/head -2 "$RIG/err")" [ "$rc" = 0 ]
	want "nothing on its error output" [ ! -s "$RIG/err" ]
	want "his bytes" /usr/bin/cmp -s "$RIG/his/umask" "$R/etc/andrux/conf/umask"
	want "the table's owner, mode and label: $(meta "$R/etc/andrux/conf/umask")" [ "$(meta "$R/etc/andrux/conf/umask")" = "644 0 0 $DATA" ]
	T=$R/etc/andrux/conf/.umask.andrux-put
	want "the lines in order" [ "$(/usr/bin/cut -d' ' -f1 "$RIG/log" | /usr/bin/tr '\n' ' ')" = "rm cat chown chmod chcon mv " ]
	want "the copy beside it, never the place" has "$RIG/log" "chown 0:0 $T"
	want "the rename last" has "$RIG/log" "mv -f $T $R/etc/andrux/conf/umask"
	want "each line shown" has "$RIG/out" "    chcon $DATA $T"
	want "read back" has "$RIG/out" "read back as the table has it"
	want "nothing left beside" [ ! -e "$T" ]
fi

# 2. A second run changes nothing; a file whose bytes or mode differ is put again.
if run_case 2; then
	puts "$RIG/his/umask" etc/andrux/conf/umask
	: > "$RIG/log"
	puts "$RIG/his/umask" etc/andrux/conf/umask
	want "a second run: exit 0, got $rc" [ "$rc" = 0 ]
	want "says so" has "$RIG/out" "nothing to do"
	want "runs nothing" [ "$(acted)" = 0 ]
	/usr/bin/chmod 600 "$R/etc/andrux/conf/umask"
	puts "$RIG/his/umask" etc/andrux/conf/umask
	want "another mode: put again" [ "$(acted)" = 6 ]
	want "as the table has it" [ "$(meta "$R/etc/andrux/conf/umask")" = "644 0 0 $DATA" ]
	: > "$RIG/log"
	echo 022 > "$RIG/his/umask"
	puts "$RIG/his/umask" etc/andrux/conf/umask
	want "other bytes: put again" [ "$(acted)" = 6 ]
	want "the new bytes" /usr/bin/cmp -s "$RIG/his/umask" "$R/etc/andrux/conf/umask"
	: > "$RIG/log"
	echo "u:object_r:other:s0" > "$RIG/meta/${R//\//%}%etc%andrux%conf%umask.label"
	puts "$RIG/his/umask" etc/andrux/conf/umask
	want "another label: put again" [ "$(acted)" = 6 ]
fi

# 3. Each place for values the table names.
if run_case 3; then
	for pair in "LANG etc/andrux/env/LANG" "shell etc/andrux/conf/shell" "processes etc/andrux/conf/limits/processes"; do
		puts "$RIG/his/${pair%% *}" "${pair#* }"
		want "${pair#* }: exit 0, got $rc: $(/usr/bin/head -1 "$RIG/err")" [ "$rc" = 0 ]
		want "${pair#* }: his bytes" /usr/bin/cmp -s "$RIG/his/${pair%% *}" "$R/${pair#* }"
		want "${pair#* }: as the table has it" [ "$(meta "$R/${pair#* }")" = "644 0 0 $DATA" ]
	done
fi

# 4. The words: two, or --guide and two; each a plain path.
if run_case 4; then
	puts
	refused "no words" "takes SRC and PLACE"
	puts "$RIG/his/umask"
	refused "one word" "takes SRC and PLACE"
	puts "$RIG/his/umask" etc/andrux/conf/umask extra
	refused "three words" "takes SRC and PLACE"
	puts --walk "$RIG/his/umask" etc/andrux/conf/umask
	refused "another word" "takes SRC and PLACE"
	puts his/umask etc/andrux/conf/umask
	refused "SRC no full path" "is no full path"
	puts "$RIG/his/../his/umask" etc/andrux/conf/umask
	refused "SRC through .." "holds a character or a form"
	puts "$RIG/his/um ask" etc/andrux/conf/umask
	refused "SRC with a space" "holds a character or a form"
	puts "$RIG/his/umask" /etc/andrux/conf/umask
	refused "PLACE a full path" "is no plain path under the system's root"
	puts "$RIG/his/umask" etc/andrux/conf/../../../usr/bin/umask
	refused "PLACE through .." "has a part that begins with a dot"
	puts "$RIG/his/umask" etc/andrux/env/.profile
	refused "PLACE a dot name" "has a part that begins with a dot"
	puts "$RIG/his/umask" etc/andrux/env/
	refused "PLACE a folder's form" "is no plain path under the system's root"
	puts "$RIG/his/umask" umask
	refused "PLACE in no folder" "is in no folder"
fi

# 5. Places the table gives no value: andrux's own, a folder with no line
# of kind v, two deep, a folder itself.
if run_case 5; then
	puts "$RIG/his/umask" usr/sbin/enter
	refused "the door" "is andrux's own"
	puts "$RIG/his/umask" etc/andrux/conf/limits
	refused "a folder of the table" "is andrux's own"
	puts "$RIG/his/umask" usr/bin/umask
	refused "a program's folder" "is no place for values"
	puts "$RIG/his/umask" etc/passwd
	refused "the users' file" "is andrux's own"
	puts "$RIG/his/umask" etc/skel/.profile
	refused "a dot name anywhere" "has a part that begins with a dot"
	puts "$RIG/his/umask" home/bin/umask
	refused "a home" "is no place for values"
	puts "$RIG/his/umask" etc/andrux/env/a/b
	refused "two deep" "is no place for values"
	puts "$RIG/his/umask" etc/andrux/conf/limits/x/y
	refused "two deep in a nested place" "is no place for values"
fi

# 6. The source: a plain file, there, no link, no folder.
if run_case 6; then
	/usr/bin/ln -s "$RIG/his/umask" "$RIG/his/link"
	puts "$RIG/his/link" etc/andrux/conf/umask
	refused "SRC a link" "is a link"
	puts "$RIG/his" etc/andrux/conf/umask
	refused "SRC a folder" "is no plain file"
	puts "$RIG/his/none" etc/andrux/conf/umask
	refused "SRC missing" "is no plain file"
fi

# 7. The folder and the place: never made, never mended, never through a link.
if run_case 7; then
	/usr/bin/rm -r "$R/etc/andrux/conf/limits"
	puts "$RIG/his/processes" etc/andrux/conf/limits/processes
	refused "the folder missing" "isn't there"
	want "and not made" [ ! -e "$R/etc/andrux/conf/limits" ]
	/usr/bin/chmod 775 "$R/etc/andrux/env"
	puts "$RIG/his/LANG" etc/andrux/env/LANG
	refused "the folder another mode" "and the table has"
	want "and not mended" [ "$(/usr/bin/stat -c %a "$R/etc/andrux/env")" = 775 ]
	/usr/bin/chmod 755 "$R/etc/andrux/env"
	echo "10123 10123" > "$RIG/meta/${R//\//%}%etc%andrux%env.own"
	puts "$RIG/his/LANG" etc/andrux/env/LANG
	refused "the folder another owner" "and the table has"
	/usr/bin/rm "$RIG/meta/${R//\//%}%etc%andrux%env.own"
	/usr/bin/rm -f "$R/etc/andrux/conf/limits/processes"
	/usr/bin/mv "$R/etc/andrux/conf/limits" "$RIG/elsewhere"
	/usr/bin/ln -s "$RIG/elsewhere" "$R/etc/andrux/conf/limits"
	puts "$RIG/his/processes" etc/andrux/conf/limits/processes
	refused "the folder a link" "is a link"
	want "nothing through it" [ ! -e "$RIG/elsewhere/processes" ]
	/usr/bin/ln -s "$RIG/his/elsewhere-file" "$R/etc/andrux/conf/umask"
	puts "$RIG/his/umask" etc/andrux/conf/umask
	refused "the place a link" "is a link"
	want "nothing through it" [ ! -e "$RIG/his/elsewhere-file" ]
	/usr/bin/mkdir "$R/etc/andrux/env/LANG"
	puts "$RIG/his/LANG" etc/andrux/env/LANG
	refused "the place a folder" "is there and no plain file"
fi

# 8. As root alone; --guide by anyone, running nothing.
if run_case 8; then
	echo 2 > "$RIG/uid"
	puts "$RIG/his/umask" etc/andrux/conf/umask
	refused "as bin" "as root only"
	puts --guide "$RIG/his/umask" etc/andrux/conf/umask
	want "--guide as bin: exit 0, got $rc" [ "$rc" = 0 ]
	want "its lines" has "$RIG/out" "chcon $DATA $R/etc/andrux/conf/.umask.andrux-put"
	want "said none run" has "$RIG/out" "none run"
	want "nothing run" [ "$(acted)" = 0 ]
	want "nothing put" [ ! -e "$R/etc/andrux/conf/umask" ]
	puts --guide "$RIG/his/umask" usr/sbin/enter
	refused "--guide checks as a run does" "is andrux's own"
	puts -h
	want "-h: exit 0" [ "$rc" = 0 ]
	want "its usage" has "$RIG/out" "usage:"
fi

# 9. A line that fails: the place as it was, the file beside it gone.
if run_case 9; then
	echo 027 > "$R/etc/andrux/conf/umask"
	for f in chown chmod chcon mv; do
		: > "$RIG/log"
		: > "$RIG/fail-$f"
		puts "$RIG/his/umask" etc/andrux/conf/umask
		/usr/bin/rm "$RIG/fail-$f"
		want "$f fails: exit 2, got $rc" [ "$rc" = 2 ]
		want "$f fails: said" has "$RIG/err" "is as it was"
		want "$f fails: the place as it was" [ "$(/usr/bin/cat "$R/etc/andrux/conf/umask")" = 027 ]
		want "$f fails: nothing left beside" [ ! -e "$R/etc/andrux/conf/.umask.andrux-put" ]
	done
	# a label the kernel took without a word and set otherwise: read back, and said
	: > "$RIG/noop-chcon"
	: > "$RIG/log"
	puts "$RIG/his/umask" etc/andrux/conf/umask
	/usr/bin/rm "$RIG/noop-chcon"
	want "a label not set: exit 2, got $rc" [ "$rc" = 2 ]
	want "a label not set: said" has "$RIG/err" "once put, and the table has"
	# a file beside it left by a cut run is taken away first
	echo stale > "$R/etc/andrux/conf/.umask.andrux-put"
	puts "$RIG/his/umask" etc/andrux/conf/umask
	want "after a cut run: exit 0, got $rc" [ "$rc" = 0 ]
	want "his bytes" /usr/bin/cmp -s "$RIG/his/umask" "$R/etc/andrux/conf/umask"
fi

if [ -n "${RIG_KEEP:-}" ]; then echo "kept: $RIG"; else case $RIG in /tmp/put-rig.[0-9]*) /usr/bin/rm -rf "$RIG" ;; esac; fi
echo "put-rig: $pass passed, $fail failed, under $SH_FORM, $(/usr/bin/date '+%F %T')"
[ "$pass" -gt 0 ] || { echo "no check ran: no case is called '$only'"; exit 2; }
[ "$fail" = 0 ]
