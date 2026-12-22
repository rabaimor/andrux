# enter-rig-group.sh: enter-rig.sh's case of the process group Android keeps
# for each app, and the door's way out of it: 45; initrc's is in case 18.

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
