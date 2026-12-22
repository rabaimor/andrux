# enter-rig-boot.sh: enter-rig.sh's cases of the boot entry, initrc: 18,
# 44, 19, 20, 21, 43, 27, 72 and 74; sourced by it after the door's cases.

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
	# setfiles: with -n it names the program asked about while $RIG/relabelled
	# is there; a run over the tree takes that away
	printf '%s\n' '#!/bin/bash' "RIG=$RIG" 'echo "setfiles $*" >> "$RIG/log"
w=walk; [ "$2" != -n ] || w=look
if [ -e "$RIG/fail-setfiles-$w" ]; then echo "setfiles: the stand-in'"'"'s $w fails" >&2; exit 1; fi
if [ $w = walk ]; then /usr/bin/rm -f "$RIG/relabelled"; elif [ -e "$RIG/relabelled" ]; then echo "${@: -1}"; fi' > "$R/usr/bin/setfiles"
	/usr/bin/chmod 755 "$R/usr/bin/dinit" "$R/usr/bin/dinitctl" "$R/usr/bin/tmpfiles" "$R/usr/bin/setfiles"
	# a real wait in the loop that waits for dinit, which starts in the background
	standin sleep 'echo "sleep $*" >> "$RIG/log"; [ "${1-}" != 0.5 ] || /usr/bin/sleep 0.05; exit 0'
}
if run_case 18; then
	dinitstand
	echo -1000 > "$RIG/proc/self/oom_score_adj"
	/usr/bin/mkdir -p "$RIG/sys/fs/cgroup"
	: > "$RIG/sys/fs/cgroup/cgroup.procs"
	echo '0::/system/uid_0/pid_812' > "$RIG/proc/self/cgroup"
	printf '# the name\n\nphone-1\n' > "$R/etc/hostname"
	echo sys.boot_completed=1 >> "$RIG/props"
	echo '24 21 0:7 / /sys/fs/cgroup rw shared:9 - cgroup2 none rw,nsdelegate' >> "$RIG/views/init.mountinfo"
	PROG=initrc
	CALLER_UMASK=027 door app 0
	want "exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "one process: nothing of it started again" [ ! -e "$RIG/shells" ]
	want "out of the caller's process group, Android 16's" has "$RIG/out" "[*] out of Android's process group, /sys/fs/cgroup: from /system/uid_0/pid_812"
	want "dinit at the hierarchy's root" [ -s "$RIG/sys/fs/cgroup/cgroup.procs" ]
	want "it went on in init's view" [ "$(lines "$RIG/log" "nsenter --mount=$RIG/proc/1/ns/mnt --")" = 1 ]
	want "dinit in its own session" has "$RIG/log" "setsid $R/usr/bin/dinit -s -o -q -l $R/var/log/dinit.log -t boot"
	want "run a RAM folder, its mode from the table" exact "$RIG/log" "mount -t tmpfs -o mode=755,nosuid,nodev tmpfs $R/run"
	want "tmp on storage, as Alpine's" [ "$(lines "$RIG/log" "tmpfs $R/tmp")" = 0 ]
	want "said, with its way to RAM" has "$RIG/out" "$R/tmp stays on storage"
	want "run's owner from the table" exact "$RIG/log" "chown 0:0 $R/run"
	want "run's label from the table" exact "$RIG/log" "setfattr -n security.selinux -v u:object_r:media_rw_data_file:s0 $R/run"
	want "run/user, 0755" exact "$RIG/log" "chmod 0755 $R/run/user"
	want "each user's of etc/passwd, sys's" exact "$RIG/log" "chown 3:3 $R/run/user/3"
	want "0700" exact "$RIG/log" "chmod 0700 $R/run/user/3"
	want "root's" exact "$RIG/log" "chown 0:0 $R/run/user/0"
	want "a new boot: tmpfiles' rules with --boot" exact "$RIG/log" "tmpfiles --create --remove --boot"
	want "tmpfiles in dinit's own environment" has "$RIG/tmpfiles.env" "PATH=$R/usr/local/bin:$R/usr/bin:/product/bin:/system/bin"
	want "sshd's environment in RAM, one line for every user" has "$R/run/sshd/android-environ.conf" "SetEnv PATH=\"$R/usr/local/bin:$R/usr/bin:/product/bin:/system/bin\" "
	want "with Android's own, by name" has "$R/run/sshd/android-environ.conf" "BOOTCLASSPATH=\"/apex/a.jar:/apex/b.jar\""
	want "LANG in it" has "$R/run/sshd/android-environ.conf" "LANG=\"C.UTF-8\""
	want "no XDG_RUNTIME_DIR, which is each user's own" hasnt "$R/run/sshd/android-environ.conf" "XDG_RUNTIME_DIR"
	want "no Match" hasnt "$R/run/sshd/android-environ.conf" "Match"
	want "/dev/shm a RAM folder, 1777" exact "$RIG/log" "mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs $RIG/dev/shm"
	want "made where it was not" [ -d "$RIG/dev/shm" ]
	want "etc/machine-id: the kernel's random id, 32 hex digits" [ "$(/usr/bin/cat "$R/etc/machine-id")" = 0a1b2c3d4e5f6789abcdef0123456789 ]
	want "0444" [ "$(/usr/bin/stat -c %a "$R/etc/machine-id")" = 444 ]
	want "the hostname, etc/hostname's first line that is no comment" [ "$(/usr/bin/cat "$RIG/proc/sys/kernel/hostname")" = phone-1 ]
	want "said" has "$RIG/out" "the machine's name, by $R/etc/hostname: phone-1"
	want "Android up: nothing waits for its init" hasnt "$RIG/out" "will still name it"
	want "tmpfiles before dinit" [ "$(/usr/bin/grep -n '^tmpfiles \|^setsid ' "$RIG/log" | /usr/bin/head -n 1 | /usr/bin/cut -d' ' -f1)" = "$(/usr/bin/grep -n '^tmpfiles ' "$RIG/log" | /usr/bin/cut -d' ' -f1)" ]
	want "its first service boot" [ "$(/usr/bin/tr '\n' ' ' < "$RIG/dinit.args")" = "-s -o -q -l $R/var/log/dinit.log -t boot " ]
	want "said" has "$RIG/out" "dinit runs; its services"
	want "the one umask, not the caller's" umask_is "$(/usr/bin/cat "$RIG/dinit.umask")" 022
	want "the OOM score Linux's default, not the caller's -1000" [ "$(/usr/bin/cat "$RIG/proc/self/oom_score_adj")" = 0 ]
	want "Android's own, by name" has "$RIG/dinit.env" "ANDROID_ROOT=/system"
	want "nothing else of Android's source" hasnt "$RIG/dinit.env" "VENDOR_ONLY"
	want "root's home" has "$RIG/dinit.env" "HOME=$R/root"
	want "TMPDIR the tree's own tmp" has "$RIG/dinit.env" "TMPDIR=$R/tmp"
	want "the one PATH" has "$RIG/dinit.env" "PATH=$R/usr/local/bin:$R/usr/bin:/product/bin:/system/bin"
	want "LANG" has "$RIG/dinit.env" "LANG=C.UTF-8"
	want "root's XDG_RUNTIME_DIR" has "$RIG/dinit.env" "XDG_RUNTIME_DIR=$R/run/user/0"
	want "root's SHELL, busybox's sh" has "$RIG/dinit.env" "SHELL=$R/usr/bin/sh"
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

# 44. tmp in RAM by etc/fstab's word, Linux's own way to opt in: a line naming
# the tree's tmp a tmpfs, its options added to the table's mode; a comment
# line, another path or another type names nothing; options a line would
# take apart refused, nothing started.
if run_case 44; then
	dinitstand
	PROG=initrc
	printf '%s\n' "# tmpfs $R/tmp tmpfs size=1m 0 0" "tmpfs /tmp tmpfs size=2m 0 0" "none $R/tmp ext4 rw 0 0" > "$R/etc/fstab"
	echo localhost > "$R/etc/hostname"
	door init 0
	want "the name as shipped, the kernel's already: nothing said of it" hasnt "$RIG/out" "the machine's name"
	want "lines that name no tmpfs for tmp: tmp on storage, exit $rc" [ "$rc" = 0 ]
	want "nothing mounted on tmp" [ "$(lines "$RIG/log" "tmpfs $R/tmp")" = 0 ]
	/usr/bin/rm -f "$RIG/dinit-up"
	/usr/bin/sed -i '/ 0:4[0-9] /d' "$RIG/views/init.mountinfo"
	: > "$RIG/log"
	printf '%s\n' "tmpfs	$R/tmp	tmpfs	size=25%,mode=1777	0 0" >> "$R/etc/fstab"
	door init 0
	want "tmp in RAM by fstab, exit $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "its options after the table's" exact "$RIG/log" "mount -t tmpfs -o mode=1777,nosuid,nodev,size=25%,mode=1777 tmpfs $R/tmp"
	want "its label from the table" exact "$RIG/log" "setfattr -n security.selinux -v u:object_r:media_rw_data_file:s0 $R/tmp"
	/usr/bin/rm -f "$RIG/dinit-up"
	: > "$RIG/log"
	printf '%s\n' "tmpfs $R/tmp tmpfs size=1m;id 0 0" >> "$R/etc/fstab"
	door init 0
	want "options a line would take apart: exit 1" [ "$rc" = 1 ]
	want "said" has "$RIG/err" "etc/fstab's options for $R/tmp"
	want "nothing started" [ "$(lines "$RIG/log" 'setsid ')" = 0 ]
	printf '%s\n' "tmpfs $R/tmp tmpfs defaults 0 0" > "$R/etc/fstab"
	/usr/bin/rm -f "$RIG/dinit-up"
	: > "$RIG/log"
	door init 0
	want "defaults: the table's mode alone" exact "$RIG/log" "mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs $R/tmp"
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
	want "it shows dinit's line" has "$RIG/out" "    setsid $R/usr/bin/dinit -s -o -q -l $R/var/log/dinit.log -t boot"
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
	: > "$RIG/mutant-nsenter"
	door app 0
	want "an nsenter that leaves it outside init's view: exit 1" [ "$rc" = 1 ]
	want "its line says so" has "$RIG/err" "setns left it in another"
	want "and starts nothing" [ ! -e "$RIG/dinit.args" ]
	/usr/bin/rm -f "$RIG/mutant-nsenter"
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
	echo phone-1 > "$R/etc/hostname"
	door init 0
	want "the same boot: exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "nothing mounted again" [ "$(lines "$RIG/log" 'mount ')" = 0 ]
	want "no rule of the boot again" [ "$(lines "$RIG/log" 'tmpfiles ')" = 0 ]
	want "said" has "$RIG/out" "$R/run is a RAM folder already: left as it is"
	want "/dev/shm left as it is" has "$RIG/out" "/dev/shm is a RAM folder already: left as it is"
	want "the hostname as it is" [ "$(/usr/bin/cat "$RIG/proc/sys/kernel/hostname")" = localhost ]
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


# 27. The boot entry's own word typed by hand outside init's view.
if run_case 27; then
	dinitstand
	PROG=initrc
	door app 0 --in-init
	want "the shell boot entry's word is none of bionicbox's: exit 2" [ "$rc" = 2 ]
	want "its line" has "$RIG/err" "no word --in-init here"
	want "nothing started" [ ! -e "$RIG/dinit.args" ]
fi

# 72. The tree's labels, which Android changes after a system update: one
# program's looked at before each start of dinit; the whole tree's set again
# when it is wrong or .autorelabel asks, which stands until a run ended well.
if run_case 72; then
	dinitstand
	PROG=initrc
	spec=$R/etc/selinux/targeted/contexts/files/file_contexts
	look="setfiles -q -n -o - $spec $R/usr/bin/busybox" walk="setfiles -q $spec $R"
	again() { /usr/bin/rm -f "$RIG/dinit-up"; : > "$RIG/log"; door init 0; }
	again
	want "as the install left them: exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "looked at" exact "$RIG/log" "$look"
	want "none set" [ "$(lines "$RIG/log" "$walk")" = 0 ]
	: > "$RIG/relabelled"
	again
	want "changed by Android: the whole tree's set again" exact "$RIG/log" "$walk"
	want "before anything is mounted or started" [ "$(/usr/bin/grep -oE '^(setfiles -q /|mount |setsid )' "$RIG/log" | /usr/bin/head -n 1)" = "setfiles -q /" ]
	want "said, with why" has "$RIG/out" "SELinux labels, which Android has changed"
	want "nothing asked for any more" [ ! -e "$R/.autorelabel" ]
	: > "$RIG/relabelled"
	: > "$RIG/fail-setfiles-walk"
	again
	want "a run that fails: dinit starts all the same, exit $rc" [ "$rc" = 0 ]
	want "said in setfiles' own words" has "$RIG/out" "the next start sets them again: setfiles: the stand-in's walk fails"
	want "still asked for" [ -e "$R/.autorelabel" ]
	/usr/bin/rm "$RIG/fail-setfiles-walk" "$RIG/relabelled"
	again
	want "one cut off, what is looked at right already: made again" exact "$RIG/log" "$walk"
	want "without a look" [ "$(lines "$RIG/log" "$look")" = 0 ]
	want "said, with why" has "$RIG/out" "SELinux labels, as .autorelabel asks"
	want "then no more" [ ! -e "$R/.autorelabel" ]
	: > "$RIG/fail-setfiles-look"
	again
	want "a look that fails: dinit starts all the same, exit $rc" [ "$rc" = 0 ]
	want "said" has "$RIG/out" "could not be looked at, and stay as they are: setfiles: the stand-in's look fails"
	want "none set" [ "$(lines "$RIG/log" "$walk")" = 0 ]
fi

# 74. A new boot before Android's own, as by an early hook: init names the
# phone localhost once initrc is done, and a process sets the name again,
# once; a name typed meanwhile stays; with Android's boot the process ends.
if run_case 74; then
	dinitstand
	PROG=initrc
	k=$RIG/proc/sys/kernel/hostname
	echo phone-1 > "$R/etc/hostname"
	door init 0
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "said" has "$RIG/out" "sets phone-1 again and ends"
	echo localhost > "$k"; /usr/bin/sleep 0.4
	want "set again after init's word" [ "$(/usr/bin/cat "$k")" = phone-1 ]
	echo localhost > "$k"; /usr/bin/sleep 0.4
	want "once" [ "$(/usr/bin/cat "$k")" = localhost ]
	/usr/bin/rm -f "$RIG/dinit-up"; door init 0
	echo typed > "$k"; /usr/bin/sleep 0.4
	want "a name typed meanwhile stays" [ "$(/usr/bin/cat "$k")" = typed ]
	echo sys.boot_completed=1 >> "$RIG/props"; /usr/bin/sleep 0.4
	echo localhost > "$k"; /usr/bin/sleep 0.4
	want "nothing waits once Android is up" [ "$(/usr/bin/cat "$k")" = localhost ]
fi
