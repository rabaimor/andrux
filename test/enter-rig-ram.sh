# enter-rig-ram.sh: enter-rig.sh's cases of what initrc mounts at a boot, 43,
# 44 and 79; sourced by it after enter-rig-boot.sh, whose dinitstand they use.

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
	want "no RAM folder mounted again" [ "$(lines "$RIG/log" 'mount -t')" = 0 ]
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

# 79. The root in a mount of its own, before run: the options of the mount it
# lies on kept, nosuid alone gone, what is mounted in it along; left as it is
# when made, and a refusal ends in a start all the same.
if run_case 79; then
	dinitstand
	PROG=initrc
	mi=$RIG/views/init.mountinfo
	/usr/bin/sed -i 's| / / rw shared:1 | / / rw,nosuid,nodev,noatime shared:1 |' "$mi"
	/usr/bin/cp "$mi" "$RIG/mi.before"
	again() { /usr/bin/rm -f "$RIG/dinit-up" "$RIG/dinit.args"; : > "$RIG/log"; door init 0; }
	again
	want "exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "the root onto itself" exact "$RIG/log" "mount -o rbind $R $R"
	want "its options kept, setuid honoured" exact "$RIG/log" "mount -o remount,bind,rw,nosuid,nodev,noatime,suid $R"
	want "before anything is mounted in it" [ "$(/usr/bin/grep -n '^mount ' "$RIG/log" | /usr/bin/grep -n "tmpfs $R/run" | /usr/bin/cut -d: -f1)" = 3 ]
	want "said" has "$RIG/out" "$R: a mount of its own, setuid programs honoured in it"
	echo "30 22 253:0 $R $R rw,nodev,noatime - ext4 /dev/root rw" >> "$mi"
	again
	want "made already: left as it is" [ "$(lines "$RIG/log" 'bind')" = 0 ]
	want "said" has "$RIG/out" "$R is a mount of its own already: left as it is"
	/usr/bin/cp "$RIG/mi.before" "$mi"; echo "31 22 0:40 / $R/run rw - tmpfs tmpfs rw" >> "$mi"
	again
	want "run mounted already: made all the same" exact "$RIG/log" "mount -o rbind $R $R"
	want "and run left as it is" [ "$(lines "$RIG/log" "tmpfs $R/run")" = 0 ]
	want "dinit started" [ -e "$RIG/dinit.args" ]
	: > "$RIG/log"; door init 0 --own-mount
	want "--own-mount: that alone, exit 0, got $rc" [ "$rc$(lines "$RIG/log" 'mount -t')" = 00 ]
	want "made" exact "$RIG/log" "mount -o rbind $R $R"
	/usr/bin/cp "$RIG/mi.before" "$mi"
	for f in bind remount; do
		: > "$RIG/fail-$f"
		again
		want "$f refused: exit 0, got $rc" [ "$rc" = 0 ]
		want "$f refused: said" has "$RIG/out" "$R could not be made a mount of its own"
		want "$f refused: dinit started" [ -e "$RIG/dinit.args" ]
		/usr/bin/rm "$RIG/fail-$f"
	done
	want "nothing left mounted by the refused one" exact "$RIG/log" "umount $R"
fi
