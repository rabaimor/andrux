#!/bin/bash
# layout-rig.sh: base-layout on a Linux machine, never a phone: its lines, its
# read-back and its check, the last against a stand-in stat that answers from a
# list. Nothing here is root and nothing is made outside /tmp. Inside the same
# capped scope as the door's rig:
#   systemd-run --user --scope -q -p TasksMax=300 -p MemoryMax=1G timeout 300 bash test/layout-rig.sh
# Under another shell than bash: RIG_SH, its full path, as
#   RIG_SH=/usr/bin/mksh bash test/layout-rig.sh
# mksh being Android's own sh; written into the stand-in sh's text.
set -u
PATH=/usr/bin
export PATH
case $(/usr/bin/cat /proc/self/cgroup) in
*run-*.scope*) ;;
*) echo "not inside a systemd scope with a task cap: start it by the line in this file's head; nothing ran"; exit 2 ;;
esac
HERE=$(cd "$(/usr/bin/dirname "$0")/.." && pwd -P)
TREE=${RIG_TREE:-$HERE/tree}
SH_FORM=${RIG_SH:-/bin/bash}
case $SH_FORM in
/*[!A-Za-z0-9._/-]*|[!/]*) echo "RIG_SH takes a full path of plain characters, and '$SH_FORM' is none: nothing ran"; exit 2 ;;
esac
[ -f "$SH_FORM" ] && [ -x "$SH_FORM" ] || { echo "the rig's shell, $SH_FORM, is not there or can't be run: nothing ran"; exit 2; }
RIG=/tmp/layout-rig.$$
pass=0; fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
want() { local what=$1; shift; if "$@"; then ok; else bad "$what"; fi; }
/usr/bin/rm -rf "$RIG"; /usr/bin/mkdir -p "$RIG/bin"
/usr/bin/cp -R "$TREE" "$RIG/root"
/usr/bin/sed -i "s|/system/bin|$RIG/bin|g" "$RIG/root/usr/bin/base-layout"
printf '%s\n' '#!/bin/bash' "exec $SH_FORM \"\$@\"" > "$RIG/bin/sh"
# stat and readlink answer from the list $RIG/state: "path|what stat prints" and "path>target"
printf '%s\n' '#!/bin/bash' 'RIG=${0%/bin/*}' 'p=${@: -1}' 'while IFS="|" read -r a b; do if [ "$a" = "$p" ]; then echo "$b"; exit 0; fi; done < "$RIG/state"' 'echo "stat: $p: No such file or directory"; exit 1' > "$RIG/bin/stat"
printf '%s\n' '#!/bin/bash' 'RIG=${0%/bin/*}' 'while IFS=">" read -r a b; do if [ "$a" = "$1" ]; then echo "$b"; exit 0; fi; done < "$RIG/links"' 'exit 1' > "$RIG/bin/readlink"
# ls -1Zd answers a link's own label from the list $RIG/lslabels: "path|label"
printf '%s\n' '#!/bin/bash' 'RIG=${0%/bin/*}' '[ "$1" = -1Zd ] && [ $# = 2 ] || { echo "ls stand-in: -1Zd PATH only" >&2; exit 97; }' 'while IFS="|" read -r a b; do if [ "$a" = "$2" ]; then echo "$b $2"; exit 0; fi; done < "$RIG/lslabels"' 'echo "ls: $2: No such file or directory"; exit 1' > "$RIG/bin/ls"
/usr/bin/chmod 755 "$RIG/bin/sh" "$RIG/bin/stat" "$RIG/bin/readlink" "$RIG/bin/ls"
T="$RIG/root/usr/bin/base-layout"
L() { "$SH_FORM" "$T" "$@"; }

L lines --root /data/sysroot --from /src > "$RIG/lines" 2> "$RIG/err"; want "lines: exit 0" [ $? = 0 ]
want "lines: silent on the error output" [ ! -s "$RIG/err" ]
want "the root's folder first" [ "$(/usr/bin/sed -n 1p "$RIG/lines")" = "mkdir /data/sysroot" ]
want "its owner by a line of its own, root by default" [ "$(/usr/bin/sed -n 2p "$RIG/lines")" = "chown 0:0 /data/sysroot" ]
want "its mode" [ "$(/usr/bin/sed -n 3p "$RIG/lines")" = "chmod 755 /data/sysroot" ]
want "its label" [ "$(/usr/bin/sed -n 4p "$RIG/lines")" = "chcon u:object_r:media_rw_data_file:s0 /data/sysroot" ]
want "a program folder's label" /usr/bin/grep -qxF "chcon u:object_r:system_file:s0 /data/sysroot/usr/lib" "$RIG/lines"
want "a link" /usr/bin/grep -qxF "ln -sn usr/bin /data/sysroot/bin" "$RIG/lines"
want "a link's owner, the link's own" /usr/bin/grep -qxF "chown -h 0:0 /data/sysroot/bin" "$RIG/lines"
want "a program copied in" /usr/bin/grep -qxF "cp /src/usr/bin/base-layout /data/sysroot/usr/bin/base-layout" "$RIG/lines"
want "its mode" /usr/bin/grep -qxF "chmod 755 /data/sysroot/usr/bin/base-layout" "$RIG/lines"
want "tmp sticky and root's" /usr/bin/grep -qxF "chmod 1777 /data/sysroot/tmp" "$RIG/lines"
want "root's home tight" /usr/bin/grep -qxF "chmod 700 /data/sysroot/root" "$RIG/lines"
want "no line for home/*" [ "$(/usr/bin/grep -c 'home/\*' "$RIG/lines")" = 0 ]
want "every folder is made before anything in it" /usr/bin/awk '$1=="mkdir"{made[$2]=1} {p=$NF; sub(/\/[^\/]*$/,"",p); if (p!="/data" && !(p in made)) {print "not yet made: " p " for " $0; bad=1}} END{exit bad}' "$RIG/lines"
want "every folder its label before a file is copied into it" /usr/bin/awk '$1=="chcon"{lab[$NF]=1} $1=="cp"{p=$NF; sub(/\/[^\/]*$/,"",p); if (!(p in lab)) bad=1} END{exit bad}' "$RIG/lines"
L undo --root /data/sysroot > "$RIG/undo"; want "undo: exit 0" [ $? = 0 ]
want "undo: the root's folder last" [ "$(/usr/bin/tail -n 1 "$RIG/undo")" = "rmdir /data/sysroot" ]
want "undo: a file by rm, by its name" /usr/bin/grep -qxF "rm /data/sysroot/usr/bin/base-layout" "$RIG/undo"
want "undo: a link by rm" /usr/bin/grep -qxF "rm /data/sysroot/bin" "$RIG/undo"
want "undo: no rm with a flag" [ "$(/usr/bin/grep -c '^rm -' "$RIG/undo")" = 0 ]
# a path is made by mkdir, cp or ln, a users' file by the first of its two lines
want "undo: as many lines as the tree has paths" [ "$(/usr/bin/wc -l < "$RIG/undo")" = "$(/usr/bin/grep -c '^mkdir \|^cp \|^ln \|^\[ -e ' "$RIG/lines")" ]
want "undo: nothing removed before what is in it" /usr/bin/awk '{p=$2; gone[p]=1; q=p; sub(/\/[^\/]*$/,"",q); if (q in gone) {print "its folder went first: " p; bad=1}} END{exit bad}' "$RIG/undo"
L lines --root /data/sysroot > "$RIG/lines2"; want "without --from no copy line" [ "$(/usr/bin/grep -c '^cp ' "$RIG/lines2")" = 0 ]

# the table's links, each with where it leads
links() {
	printf '/data/sysroot/%s\n' 'usr/sbin>bin' 'bin>usr/bin' 'sbin>usr/bin' 'lib>usr/lib' 'etc/os-release>../usr/lib/os-release' \
		'var/spool/cron/crontabs>../../../etc/crontabs' 'var/spool/mail>../mail' 'var/run>../run' 'var/lock>../run/lock'
}
# a tree that is as the table has it: built from expect itself
L expect --root /data/sysroot > "$RIG/expect"; want "expect: exit 0" [ $? = 0 ]
L read --root /data/sysroot > "$RIG/read"
want "the read-back: three lines, stat's, the labels by ls, the links' targets" [ "$(/usr/bin/wc -l < "$RIG/read")" = 3 ]
want "stat's line names every path" [ "$(/usr/bin/sed -n 1p "$RIG/read" | /usr/bin/tr ' ' '\n' | /usr/bin/grep -c '^/data/sysroot')" = "$(/usr/bin/grep -c '^[0-9].* /data/sysroot' "$RIG/expect")" ]
want "it asks no label, to which Android 7 to 9's stat says ?" [ "$(/usr/bin/sed -n 1p "$RIG/read" | /usr/bin/cut -d"'" -f2)" = "%a %u %g %F %n" ]
want "every path's own label read by ls -Z, one a time" [ "$(/usr/bin/sed -n 2p "$RIG/read")" = "for p in $(/usr/bin/sed -n 1p "$RIG/read" | /usr/bin/cut -d"'" -f3 | /usr/bin/sed 's/^ //'); do ls -1Zd \$p; done" ]
want "each link's target by readlink, one a time, as Android 7 to 9's takes them" [ "$(/usr/bin/sed -n 3p "$RIG/read")" = "for p in $(links | /usr/bin/cut -d'>' -f1 | /usr/bin/paste -sd' '); do readlink \$p; done" ]
want "expect: a folder's line as toybox prints it" /usr/bin/grep -qxF "755 0 0 directory /data/sysroot/usr/bin" "$RIG/expect"
want "expect: its label, as ls -1Zd prints it" /usr/bin/grep -qxF "u:object_r:system_file:s0 /data/sysroot/usr/bin" "$RIG/expect"
want "expect: a link's" /usr/bin/grep -qxF "777 0 0 symbolic link /data/sysroot/sbin" "$RIG/expect"
want "expect: a link's own label" /usr/bin/grep -qxF "u:object_r:media_rw_data_file:s0 /data/sysroot/sbin" "$RIG/expect"
want "expect: the links' targets last" [ "$(/usr/bin/tail -n "$(links | /usr/bin/wc -l)" "$RIG/expect")" = "$(links | /usr/bin/cut -d'>' -f2)" ]
/usr/bin/grep '^[0-9].* /data/sysroot' "$RIG/expect" | /usr/bin/sed 's/^\(.*\) \(\/data\/sysroot[^ ]*\)$/\2|\1/' > "$RIG/state"
/usr/bin/grep '^u:.* /data/sysroot' "$RIG/expect" | /usr/bin/sed 's/^\(.*\) \(\/data\/sysroot[^ ]*\)$/\2|\1/' > "$RIG/lslabels"
/usr/bin/cp "$RIG/lslabels" "$RIG/lslabels.good"
links > "$RIG/links"
L check --root /data/sysroot > "$RIG/check"; want "check on a tree as the table has it: exit 0" [ $? = 0 ]
/usr/bin/cp "$RIG/state" "$RIG/state.good"
# one difference at a time
/usr/bin/sed -i 's#^/data/sysroot/usr|755 #/data/sysroot/usr|700 #' "$RIG/state"
L check --root /data/sysroot > "$RIG/check"; want "a mode as a root shell with a tight umask gives it: exit 1" [ $? = 1 ]
want "named" /usr/bin/grep -qF "differs: /data/sysroot/usr" "$RIG/check"
want "one difference" /usr/bin/grep -qF "1 differences" "$RIG/check"
/usr/bin/cp "$RIG/state.good" "$RIG/state"; /usr/bin/sed -i 's#^\(/data/sysroot/usr/bin/base-layout|.*\)system_file#\1shell_data_file#' "$RIG/lslabels"
L check --root /data/sysroot > "$RIG/check"; want "a label a rename carried: exit 1" [ $? = 1 ]
want "a label a rename carried: named" /usr/bin/grep -qF "differs: /data/sysroot/usr/bin/base-layout's own label" "$RIG/check"
/usr/bin/cp "$RIG/lslabels.good" "$RIG/lslabels"
/usr/bin/cp "$RIG/state.good" "$RIG/state"; /usr/bin/sed -i '\#^/data/sysroot/run|#d' "$RIG/state"
L check --root /data/sysroot > "$RIG/check"; want "a folder that is not there: exit 1" [ $? = 1 ]
/usr/bin/cp "$RIG/state.good" "$RIG/state"; printf '%s\n' '/data/sysroot/usr/sbin>bin' '/data/sysroot/bin>usr/lib' '/data/sysroot/sbin>usr/bin' '/data/sysroot/lib>usr/lib' '/data/sysroot/etc/os-release>../usr/lib/os-release' > "$RIG/links"
L check --root /data/sysroot > "$RIG/check"; want "a link that leads elsewhere: exit 1" [ $? = 1 ]
/usr/bin/cp "$RIG/state.good" "$RIG/state"; /usr/bin/sed -i 's#^\(/data/sysroot/tmp|\)1777 0 0#\11777 2 2#' "$RIG/state"
links > "$RIG/links"
L check --root /data/sysroot > "$RIG/check"; want "an owner: exit 1" [ $? = 1 ]
/usr/bin/cp "$RIG/state.good" "$RIG/state"; /usr/bin/sed -i 's#^\(/data/sysroot/bin|\).*#\1u:object_r:system_file:s0#' "$RIG/lslabels"
L check --root /data/sysroot > "$RIG/check"; want "a link's own label: exit 1" [ $? = 1 ]
want "a link's own label: named" /usr/bin/grep -qF "differs: /data/sysroot/bin's own label" "$RIG/check"
want "a link's own label: one difference" /usr/bin/grep -qF "1 differences" "$RIG/check"
/usr/bin/cp "$RIG/lslabels.good" "$RIG/lslabels"
# The users' files: two lines each, run on the phone, so the ids are its own;
# written only when missing, from the tool's own words, never through a link.
printf '%s\n' '#!/bin/bash' 'RIG=${0%/bin/*}' '[ ! -e "$RIG/fail-id" ] || exit 1' 'case "$1 $2" in' \
	'"-u root") echo 0 ;; "-u bin") echo 2 ;; "-u system") echo 1000 ;; "-u shell") echo 2000 ;; "-u alice") echo 7777 ;;' \
	'"-g root") echo 0 ;; "-g bin") echo 2 ;; "-g system") echo 1000 ;; "-g shell") echo 2000 ;; "-g alice") echo 7777 ;; "-g inet") echo 3003 ;;' \
	'"-gn root") echo root ;; "-gn bin") echo bin ;; "-gn system") echo system ;; "-gn shell") echo shell ;; "-gn alice") echo alice ;; "-gn inet") echo inet ;;' \
	'*) echo "id: no such user" >&2; exit 1 ;;' 'esac' > "$RIG/bin/id"
/usr/bin/chmod 755 "$RIG/bin/id"
want "lines: a users' file only when missing, by the tool's own word" /usr/bin/grep -qxF "[ -e /data/sysroot/etc/passwd ] || [ -L /data/sysroot/etc/passwd ] || /data/sysroot/usr/bin/base-layout passwd > /data/sysroot/etc/passwd.new" "$RIG/lines"
want "then moved only when it holds something, never over a file" /usr/bin/grep -qxF "[ ! -s /data/sysroot/etc/passwd.new ] || mv -n /data/sysroot/etc/passwd.new /data/sysroot/etc/passwd" "$RIG/lines"
want "then its owner, as any file's" /usr/bin/grep -qxF "chown 0:0 /data/sysroot/etc/passwd" "$RIG/lines"
want "etc/group's the same way" /usr/bin/grep -qxF "[ -e /data/sysroot/etc/group ] || [ -L /data/sysroot/etc/group ] || /data/sysroot/usr/bin/base-layout group > /data/sysroot/etc/group.new" "$RIG/lines"
want "the tool copied in before a line runs it" /usr/bin/awk '/^cp .*\/usr\/bin\/base-layout /{c=NR} /base-layout passwd >/{if (!c || c > NR) bad=1} END{exit bad}' "$RIG/lines"
want "its users' part copied in before it too" /usr/bin/awk '/^cp .*\/usr\/lib\/base\/users /{c=NR} /base-layout passwd >/{if (!c || c > NR) bad=1} END{exit bad}' "$RIG/lines"
want "expect: a users' file as a file" /usr/bin/grep -qxF "644 0 0 regular file /data/sysroot/etc/passwd" "$RIG/expect"
want "undo: a users' file by rm" /usr/bin/grep -qxF "rm /data/sysroot/etc/group" "$RIG/undo"
want "etc/shadow's the same way" /usr/bin/grep -qxF "[ -e /data/sysroot/etc/shadow ] || [ -L /data/sysroot/etc/shadow ] || /data/sysroot/usr/bin/base-layout shadow > /data/sysroot/etc/shadow.new" "$RIG/lines"
want "expect: etc/shadow root's, 600" /usr/bin/grep -qxF "600 0 0 regular file /data/sysroot/etc/shadow" "$RIG/expect"
L passwd > "$RIG/passwd" 2> "$RIG/err"; want "passwd: exit 0" [ $? = 0 ]
want "passwd: root, system and shell, from the ids, then Alpine's sshd, homes under the tool's root; no line for the main user, which the take writes" [ "$(/usr/bin/cat "$RIG/passwd")" = "root:x:0:0::$RIG/root/root:$RIG/root/usr/bin/ash
system:x:1000:1000::$RIG/root/home/system:$RIG/root/usr/bin/nologin
shell:x:2000:2000::$RIG/root/home/shell:$RIG/root/usr/bin/nologin
sshd:x:22:22:sshd:/dev/null:$RIG/root/usr/bin/nologin" ]
L group > "$RIG/group"; want "group: each its own, inet naming all but root, then Alpine's sshd and nogroup; no line for 3" [ "$(/usr/bin/cat "$RIG/group")" = "root:x:0:
system:x:1000:
shell:x:2000:
inet:x:3003:system,shell
sshd:x:22:
nogroup:x:65533:" ]
L shadow > "$RIG/shadow" 2> "$RIG/err"; want "shadow: exit 0" [ $? = 0 ]
want "shadow: a line for each user of passwd, locked, root by *, the rest by !" [ "$(/usr/bin/cat "$RIG/shadow")" = "root:*::0:::::
system:!::0:::::
shell:!::0:::::
sshd:!::0:::::" ]
want "shadow: the users of passwd and no other" [ "$(/usr/bin/cut -d: -f1 "$RIG/shadow")" = "$(/usr/bin/cut -d: -f1 "$RIG/passwd")" ]
L passwd --root /data/sysroot > "$RIG/passwd2"; want "homes under the root named" /usr/bin/grep -qxF "system:x:1000:1000::/data/sysroot/home/system:/data/sysroot/usr/bin/nologin" "$RIG/passwd2"
printf '%s\n' 'user alice' > "$RIG/root/etc/enter.conf"
L passwd > "$RIG/passwd"; want "enter.conf's main user names no line" [ "$(/usr/bin/grep -c '^alice:' "$RIG/passwd")" = 0 ]
/usr/bin/rm "$RIG/root/etc/enter.conf"
# Alpine's fixed groups leave a name or number taken above as it is: a group
# of Android's named sshd keeps its line, and a group already 65533 is not
# named nogroup again
/usr/bin/sed -i 's|"-gn system") echo system ;;|"-gn system") echo sshd ;;|; s|"-g shell") echo 2000 ;;|"-g shell") echo 65533 ;;|' "$RIG/bin/id"
/usr/bin/grep -q '"-gn system") echo sshd' "$RIG/bin/id" && /usr/bin/grep -q '"-g shell") echo 65533' "$RIG/bin/id" || bad "the rig's id did not learn the clashes"
L group > "$RIG/group"; want "a group of Android's named sshd: Alpine's sshd group left out" [ "$(/usr/bin/grep -c '^sshd:' "$RIG/group")" = 1 ] && /usr/bin/grep -qxF "sshd:x:1000:" "$RIG/group"
want "a group already 65533: no nogroup beside it" [ "$(/usr/bin/grep -c ':65533:' "$RIG/group")" = 1 ] && /usr/bin/grep -qxF "shell:x:65533:" "$RIG/group"
/usr/bin/sed -i 's|"-gn system") echo sshd ;;|"-gn system") echo system ;;|; s|"-g shell") echo 65533 ;;|"-g shell") echo 2000 ;;|' "$RIG/bin/id"
: > "$RIG/fail-id"
L passwd > "$RIG/passwd" 2> "$RIG/err"; want "Android gives no number: exit 2" [ $? = 2 ]
want "and nothing printed" [ ! -s "$RIG/passwd" ]
want "said" /usr/bin/grep -qF "no number for 'root'" "$RIG/err"
/usr/bin/rm "$RIG/fail-id"
# the two lines run in a scratch root, each as a line alone: written once, then
# the system's, kept as it is at every run after
S=$RIG/s
/usr/bin/mkdir -p "$S/usr/bin" "$S/usr/lib/base" "$S/etc"
/usr/bin/cp "$T" "$S/usr/bin/base-layout"
/usr/bin/cp "$TREE/usr/lib/base/layout" "$S/usr/lib/base/layout"
/usr/bin/cp "$TREE/usr/lib/base/users" "$S/usr/lib/base/users"
"$SH_FORM" "$S/usr/bin/base-layout" lines --root "$S" > "$RIG/slines"
/usr/bin/grep -F "$S/etc/passwd" "$RIG/slines" | /usr/bin/grep -v '^ch' > "$RIG/sp"
want "two lines make etc/passwd" [ "$(/usr/bin/wc -l < "$RIG/sp")" = 2 ]
run_two() { while IFS= read -r l; do "$SH_FORM" -c "$l" 2>> "$RIG/serr"; done < "$RIG/sp"; }
run_two
want "etc/passwd written from the ids" [ "$(/usr/bin/sed -n 1p "$S/etc/passwd")" = "root:x:0:0::$S/root:$S/usr/bin/ash" ]
want "nothing beside it left" [ ! -e "$S/etc/passwd.new" ]
printf '%s\n' "alice:x:7777:7777::$S/home/alice:" >> "$S/etc/passwd"
/usr/bin/cp "$S/etc/passwd" "$RIG/passwd.had"
run_two
want "run again: the system's file kept as it was" /usr/bin/cmp -s "$S/etc/passwd" "$RIG/passwd.had"
want "and nothing beside it" [ ! -e "$S/etc/passwd.new" ]
/usr/bin/rm "$S/etc/passwd"; /usr/bin/ln -s "$RIG/nowhere" "$S/etc/passwd"
run_two
want "a link leading nowhere: left a link" [ -L "$S/etc/passwd" ]
want "nothing made where it leads" [ ! -e "$RIG/nowhere" ]
want "nothing beside it" [ ! -e "$S/etc/passwd.new" ]
/usr/bin/rm "$S/etc/passwd"; : > "$RIG/fail-id"
run_two
want "Android giving no id: no etc/passwd made" [ ! -e "$S/etc/passwd" ]
/usr/bin/rm -f "$RIG/fail-id" "$S/etc/passwd.new"
# the base's owner is one value: root by default, so no line of the base names another owner
want "by default, no line of the base names a user" [ "$(/usr/bin/grep -c 'chown [1-9][0-9]*:\|chown -h [1-9][0-9]*:' "$RIG/lines2")" = 0 ]
/usr/bin/sed -i 's/^= base 0$/= base 2/' "$RIG/root/usr/lib/base/layout"
L lines --root /data/sysroot > "$RIG/lines3"
want "one value changes every line of the base's owner" [ "$(/usr/bin/grep -c 'chown 0:0\|chown -h 0:0' "$RIG/lines3")" = 6 ]
want "and no other line" [ "$(/usr/bin/diff "$RIG/lines2" "$RIG/lines3" | /usr/bin/grep '^[<>]' | /usr/bin/grep -vc '^[<>] chown ')" = 0 ]
want "tmp, root's home and etc/shadow stay root's either way" [ "$(/usr/bin/grep -c 'chown 0:0 /data/sysroot/tmp\|chown 0:0 /data/sysroot/root\|chown 0:0 /data/sysroot/etc/shadow' "$RIG/lines3")" = 3 ]
# a table with a fault ends before any line is printed for it
printf '%s\n' 'usr d base base 75 data' >> "$RIG/root/usr/lib/base/layout"
L lines --root /data/sysroot > /dev/null 2> "$RIG/err"; want "a bad mode: exit 2" [ $? = 2 ]
want "its line named" /usr/bin/grep -qF "the mode of usr" "$RIG/err"
L lines --root 'relative' > /dev/null 2>&1; want "a root that is no full path: exit 2" [ $? = 2 ]
L lines --root '/a b' > /dev/null 2>&1; want "a root with a blank: exit 2" [ $? = 2 ]
L nosuch > /dev/null 2>&1; want "an unknown word: exit 2" [ $? = 2 ]
/usr/bin/cp "$RIG/lines" /tmp/layout-rig.lines; /usr/bin/cp "$RIG/expect" /tmp/layout-rig.expect; /usr/bin/cp "$RIG/read" /tmp/layout-rig.read
case $RIG in /tmp/layout-rig.[0-9]*) /usr/bin/rm -rf "$RIG" ;; esac
echo "layout-rig: $pass passed, $fail failed, under $SH_FORM, $(/usr/bin/date '+%F %T')"
[ "$pass" -gt 0 ] && [ "$fail" = 0 ]
