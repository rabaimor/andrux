# enter-rig-group.sh: enter-rig.sh's cases of the kernel's groups: the process
# group Android keeps for each app and the door's way out of it, 45, initrc's
# in case 18; and the memory group an owner's limit makes, 66 to 69.

# 45. From an app's shell: the session out of that app's process group,
# where Android up to 15 has it and where 16 does; a caller in no such group
# is moved nowhere, and a move that fails is said, the session going on.
if run_case 45; then
	/usr/bin/mkdir -p "$RIG/sys/fs/cgroup"
	# the hierarchy as init's view and an app's show it
	for v in init app; do echo '24 21 0:7 / /sys/fs/cgroup rw shared:9 - cgroup2 none rw,nsdelegate' >> "$RIG/views/$v.mountinfo"; done
	for g in /uid_10321/pid_4321 /apps/uid_10321/pid_4321/inner; do
		echo "0::$g" > "$RIG/proc/self/cgroup"
		: > "$RIG/sys/fs/cgroup/cgroup.procs"
		door app 0 --verbose -c true
		want "exit 0 from $g, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
		want "moved to the hierarchy's root" [ -s "$RIG/sys/fs/cgroup/cgroup.procs" ]
		want "said by --verbose" has "$RIG/err" "out of Android's process group, /sys/fs/cgroup: from $g"
	done
	door app 2000 --guide
	want "the guide shows the line" exact "$RIG/err" '    echo $$ > /sys/fs/cgroup/cgroup.procs'
	for g in / /uid_10321 /system /uid_x/pid_4 /uid_1/uid_2/pid_; do
		echo "0::$g" > "$RIG/proc/self/cgroup"
		: > "$RIG/sys/fs/cgroup/cgroup.procs"
		door app 0 -c true
		want "in no process group, $g: moved nowhere" [ "$rc" = 0 -a ! -s "$RIG/sys/fs/cgroup/cgroup.procs" ]
	done
	echo '0::/uid_10321/pid_4321' > "$RIG/proc/self/cgroup"
	/usr/bin/rm -rf "$RIG/sys/fs/cgroup"
	door app 0 -c true
	want "a move that fails: the session goes on" [ "$rc" = 0 ]
	want "said" has "$RIG/err" "[!] still in Android's process group, /sys/fs/cgroup/uid_10321/pid_4321: "
fi

# memgroups FORM: the kernel's memory groups as a phone has them: v1, in a
# hierarchy of their own beside the one tree, Android 14's; v2, in that tree,
# Android 16's; none, a kernel that has none of them.
memgroups() {
	local v
	/usr/bin/mkdir -p "$RIG/sys/fs/cgroup"
	echo 'cpu pids' > "$RIG/sys/fs/cgroup/cgroup.controllers"
	[ "$1" != v2 ] || echo 'cpu memory pids' > "$RIG/sys/fs/cgroup/cgroup.controllers"
	: > "$RIG/sys/fs/cgroup/cgroup.subtree_control"
	printf '%s\n' '5:memory:/apps' '0::/' > "$RIG/proc/self/cgroup"
	for v in init app; do echo '24 21 0:7 / /sys/fs/cgroup rw shared:9 - cgroup2 none rw,nsdelegate' >> "$RIG/views/$v.mountinfo"; done
	[ "$1" = v1 ] || return 0
	/usr/bin/mkdir -p "$RIG/dev/memcg"
	for v in init app; do echo '25 21 0:8 / /dev/memcg rw shared:10 - cgroup none rw,memory' >> "$RIG/views/$v.mountinfo"; done
}
# limit [VALUE]: the one memory line of enter.conf, none without a value; the log emptied
limit() {
	/usr/bin/sed -i '/^memory/d' "$R/etc/enter.conf"
	[ $# = 0 ] || echo "memory $1" >> "$R/etc/enter.conf"
	: > "$RIG/log"
}
# what the kernel was told, FILE=WORDS each, in its order; a process's own number as me
told() { /usr/bin/sed -n "s|^echo \(.*\) > $RIG/.*/\([^/]*\)\$|\2=\1|p" "$RIG/log" | /usr/bin/sed 's/^cgroup.procs=[0-9][0-9]*$/cgroup.procs=me/' | /usr/bin/tr '\n' ' '; }
at() { /usr/bin/grep -n -m1 -- "$1" "$RIG/log" | /usr/bin/cut -d: -f1; }

# 66. The memory limit from the door, Android 14's groups: nothing without the
# line; with it the group, its two limits, the session into it before the
# drop; the next session into it alone; a value raised or lowered since, in
# the one order v1's kernel takes.
if run_case 66; then
	memgroups v1
	G=/dev/memcg/root
	door app 0 -c true
	want "as shipped, no line: no group, exit $rc" [ "$rc" = 0 -a ! -e "$RIG$G" -a -z "$(told)" ]
	limit 1500M
	door app 2000 --guide
	for l in "mkdir $G" "echo 1 > $G/memory.use_hierarchy" "echo 1572864000 > $G/memory.limit_in_bytes" "echo 2097152000 > $G/memory.memsw.limit_in_bytes" "echo \$\$ > $G/cgroup.procs"; do
		want "the guide's line, $l" exact "$RIG/err" "    $l"
	done
	want "and nothing done" [ ! -e "$RIG$G" -a -z "$(told)" ]
	limit 1500M
	door app 0 sys -c true
	want "a session under it: exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "the group, memory, memory with swap, then in: $(told)" [ "$(told)" = "memory.use_hierarchy=1 memory.limit_in_bytes=1572864000 memory.memsw.limit_in_bytes=2097152000 cgroup.procs=me " ]
	want "before the drop, as root" [ "$(at '/cgroup.procs$')" -lt "$(at '^drop ')" ]
	want "nothing said" [ ! -s "$RIG/err" ]
	: > "$RIG/log"
	door app 0 -c true
	want "the next session: into it alone" [ "$(told)" = "cgroup.procs=me " ]
	limit 3G
	door app 0 -c true
	want "raised past both: memory with swap first, $(told)" [ "$(told)" = "memory.memsw.limit_in_bytes=4294967296 memory.limit_in_bytes=3221225472 cgroup.procs=me " ]
	limit 1g
	door app 0 -c true
	want "lowered: memory first, whole pages, $(told)" [ "$(told)" = "memory.limit_in_bytes=1073741824 memory.memsw.limit_in_bytes=1431633920 cgroup.procs=me " ]
fi

# 67. A limit that can't be: a value that is no size, or one that would end
# the way in itself, as a size whose M was left out; and a kernel that refuses
# one. Each said, the session going on: in no new group, in one that was
# there, whose own limit holds.
if run_case 67; then
	memgroups v1
	G=/dev/memcg/root
	for v in 1500 63M lots 1500MB '1500M 2G' 99999999999999999999G ''; do
		limit "$v"
		door app 0 -c true
		want "'$v': no group, the session goes on, exit $rc" [ "$rc" = 0 -a ! -e "$RIG$G" -a -z "$(told)" ]
		want "said" has "$RIG/err" "[!] the memory limit could not be set: '$v' is no size from 64M up"
	done
	limit 1500M
	: > "$RIG/fail-memory.memsw.limit_in_bytes"
	door app 0 -c true
	want "a kernel that counts no swap: the session goes on, exit $rc" [ "$rc" = 0 ]
	want "said, by its file" has "$RIG/err" "[!] the memory limit could not be set: $G/memory.memsw.limit_in_bytes: "
	want "in no group, $(told)" [ "$(lines "$RIG/log" '/cgroup.procs')" = 0 ]
	want "which is taken away again" exact "$RIG/log" "rmdir $RIG$G"
	/usr/bin/rm "$RIG/fail-memory.memsw.limit_in_bytes"; /usr/bin/rm -rf "$RIG$G"
	limit 64M
	door app 0 -c true
	want "64M, the least: taken" [ "$(told)" = "memory.use_hierarchy=1 memory.limit_in_bytes=67108864 memory.memsw.limit_in_bytes=89456640 cgroup.procs=me " ]
	limit 80M
	: > "$RIG/fail-memory.limit_in_bytes"
	door app 0 -c true
	want "a new value refused: said" has "$RIG/err" "[!] the memory limit could not be set: $G/memory.limit_in_bytes: "
	want "into the group that was there, $(told)" [ "$(lines "$RIG/log" '/cgroup.procs')" = 1 ]
	want "which stays" [ "$(lines "$RIG/log" 'rmdir ')" = 0 ]
fi

# 68. The same by the one tree, Android 16's: memory handed on to the root's
# groups first, once, swap counted alone; and a tree without memory.
if run_case 68; then
	memgroups v2
	G=/sys/fs/cgroup/root
	echo '0::/apps/uid_10321/pid_4321' > "$RIG/proc/self/cgroup"
	limit 1500M
	door app 0 -c true
	want "memory handed on, the group, its limits, then in: $(told)" [ "$(told)" = "cgroup.subtree_control=+memory memory.max=1572864000 memory.swap.max=524288000 cgroup.procs=me " ]
	want "nothing said, exit $rc" [ "$rc" = 0 -a ! -s "$RIG/err" ]
	echo 'cpu memory' > "$RIG/sys/fs/cgroup/cgroup.subtree_control"
	limit 1500M
	door app 0 -c true
	want "handed on already: into it alone" [ "$(told)" = "cgroup.procs=me " ]
	/usr/bin/rm -rf "$RIG$G"
	echo 'cpu pids' > "$RIG/sys/fs/cgroup/cgroup.controllers"
	limit 1500M
	door app 0 -c true
	want "a kernel without memory groups: the session goes on, exit $rc" [ "$rc" = 0 -a ! -e "$RIG$G" -a -z "$(told)" ]
	want "said" has "$RIG/err" "[!] the memory limit could not be set: no memory groups of the kernel's are mounted here"
fi

# 69. The memory limit from the boot entry: itself into the group before dinit,
# so dinit and every service are born there; without one it can set, dinit all
# the same.
if run_case 69; then
	dinitstand
	PROG=initrc
	memgroups v1
	G=/dev/memcg/root
	limit 1500M
	door app 0
	want "dinit runs, exit $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 -a -e "$RIG/dinit.args" ]
	want "the group and its limits: $(told)" [ "$(told)" = "memory.use_hierarchy=1 memory.limit_in_bytes=1572864000 memory.memsw.limit_in_bytes=2097152000 cgroup.procs=me " ]
	want "in it before dinit starts" [ "$(at '/cgroup.procs$')" -lt "$(at '^setsid .*/dinit ')" ]
	want "shown" exact "$RIG/out" "    echo 2097152000 > $G/memory.memsw.limit_in_bytes"
	/usr/bin/rm -f "$RIG/dinit-up" "$RIG/dinit.args"
	limit 1500
	door app 0
	want "a value that is none: said, dinit runs, exit $rc" [ "$rc" = 0 -a -e "$RIG/dinit.args" ]
	want "by its line" has "$RIG/out" "[!] the memory limit could not be set: '1500' is no size"
fi
