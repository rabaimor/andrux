# kernel-rig-restart.sh: kernel-rig.sh's cases 64 to 69, a restart of the
# phone heard by sud (cmd/sud/restart.rs), and 71, initrc --check; sourced inside its sandbox; its
# helpers are kernel-rig.sh's. inotify and poll are this machine's kernel's
# own. A stand-in: the tree's run/sud/android, for Android's folders and
# properties, written the way its init writes them; and dinitctl, which
# writes its words down.
a=$R/run/sud/android
printf '%s\n' '#!/usr/bin/sh' "echo \"\$*\" >> $S/ctl" > "$R/usr/bin/dinitctl"; chmod 755 "$R/usr/bin/dinitctl"
target 4755
# sud started again with these folders of Android's there, and no word of init's
sudwith() { # sudwith FOLDER..., and the file $left there from before
	kill "$sudpid"; wait "$sudpid" 2>/dev/null
	rm -rf "$a"; mkdir -p "$a"; : > "$S/ctl"; : > "$a/props"
	for d; do mkdir -p "$a/$d"; done
	[ -z "$left" ] || reason "$left"
	startsud
}
left=
word() { echo "sys.powerctl=$1" > "$a/props"; }
# a property init keeps: a new file in the old one's place; and a restart's
# reason, a file written where none was
keep() { echo x > "$a/data/property/persistent_properties.tmp"; mv "$a/data/property/persistent_properties.tmp" "$a/data/property/persistent_properties"; }
reason() { echo reboot > "$a/$1"; }
told() { sleep 0.3; tr '\n' ' ' < "$S/ctl"; }
starts() { as2000 "$R/usr/bin/su" exit 3 > "$S/o" 2>&1; rc=$?; [ $rc = 3 ]; }
switches() { awk '/ctxt_switches/ { n += $2 } END { print n }' "/proc/$sudpid/status"; }

# 64. a property kept while the phone runs on: nothing told, sud goes on
sudwith metadata/bootstat data/property
keep
check "64 a property Android keeps ends nothing: '$(told)'" test -z "$(told)"
check "64 and sud serves on" starts
n=$(switches); sleep 1
check "64 then it sleeps, woken by nothing" test "$(switches)" = "$n"
# sud started early in a boot: the last restart's reason still there, then read
# and deleted by Android, and properties kept meanwhile
left=metadata/bootstat/persist.sys.boot.reason
sudwith metadata/bootstat data/property
keep; rm "$a/$left"; keep; left=
check "64 the last restart's reason ends nothing: '$(told)'" test -z "$(told)"
sudwith metadata/bootstat data/property
keep

# 65. a restart, as init of Android 11 and later begins one, right after a
# property was kept: told, once
keep; sleep 0.1
word reboot; reason metadata/bootstat/persist.sys.boot.reason
check "65 a restart: dinit told to end the services: '$(told)'" test "$(told)" = "shutdown "
check "65 said" eval 'sudlog | grep -q "the phone goes down, reboot: dinit ends the services"'
keep
check "65 told once, whatever comes after: '$(told)'" test "$(told)" = "shutdown "
check "65 sud serves on until dinit ends it" starts

# 66. each folder alone, as Android 8, 9 and 10, and 11 on write: the reason's
# own file says it by itself, as from 15 on, where init's word can't be read,
# and no other file does; a property kept says it with init's word
for f in data/misc/reboot/last_reboot_reason metadata/bootstat/persist.sys.boot.reason; do
	sudwith "${f%/*}"
	reason "${f%/*}/other"
	check "66 another file in /${f%/*} ends nothing: '$(told)'" test -z "$(told)"
	reason "$f"
	check "66 the reason in /${f%/*}, and no word: '$(told)'" test "$(told)" = "shutdown "
	check "66 the reason said" eval 'sudlog | tail -n 1 | grep -q "the phone goes down, reboot: dinit ends the services"'
done
sudwith data/property; word shutdown,userrequested; keep
check "66 a property kept and init's word: '$(told)'" test "$(told)" = "shutdown "

# 67. init's word decides: what ends every process, and what does not
for w in reboot,recovery thermal-shutdown; do
	sudwith data/property; word "$w"; keep
	check "67 $w ends the services: '$(told)'" test "$(told)" = "shutdown "
done
for w in reboot,userspace rebooting ""; do
	sudwith data/property; word "$w"; keep
	check "67 '$w' ends nothing: '$(told)'" test -z "$(told)"
done

# 68. none of the folders, as on Android 7: said, and sud serves on
sudwith
check "68 no folder of init's: said" eval 'sudlog | tail -n 2 | grep -q "a restart can.t be heard"'
check "68 and sud serves on" starts

# 69. once dinit has ended the services, what is mounted inside the tree is
# taken off, and nothing before: run, a RAM folder, and an owner's own mount
# with a space in its name. dinitctl waits for dinit's end, here half a second,
# and says whether run was still there then
inside() { grep -c " $R/[^ ]* " /proc/self/mountinfo; }
printf '%s\n' '#!/usr/bin/sh' "sleep 0.5" "echo \"\$* \$(grep -c ' $R/run ' /proc/self/mountinfo)\" >> $S/ctl" 'exit $(cat '"$S/rc"')' > "$R/usr/bin/dinitctl"
down() { # down EXIT: the mounts made, sud in them, a restart begun
	kill "$sudpid"; wait "$sudpid" 2>/dev/null
	echo "$1" > "$S/rc"; mkdir -p "$R/home/a b"
	mount -t tmpfs tmpfs "$R/run"; mount -t tmpfs tmpfs "$R/home/a b"; mkdir -p "$R/run/sud"
	sudwith metadata/bootstat
	reason metadata/bootstat/persist.sys.boot.reason; sleep 0.2
}
down 0
last=$(pgrep -P "$sudpid")
check "69 the wait for dinit in a session of its own" test "$(ps -o sid= -p "$last" | tr -d ' ')" = "$last"
kill -TERM "$last" $(pgrep -P "$last") "$sudpid"; wait "$sudpid" 2>/dev/null
check "69 until dinit's end all of it stays: $(inside)" test "$(inside)" = 2
sleep 0.8
check "69 dinit told, run there to its end: '$(told)'" test "$(told)" = "shutdown 1 "
check "69 then nothing is mounted inside the tree: $(inside)" test "$(inside)" = 0
startsud
down 1; sleep 0.8
check "69 dinit's end not reached: all of it stays: $(inside)" test "$(inside)" = 2
check "69 and it is said" eval 'sudlog | tail -n 1 | grep -q "what is mounted stays"'
umount "$R/home/a b" "$R/run"

# 71. initrc --check in a view of its own, the root's folder nosuid as Android's
# /data: a user's start of a setuid program by the kernel, from the folder
# mounted onto itself, real; and nothing of it left, mounted or on disk
phone() { # phone OPTIONS: --check there, then what it left
	unshare --mount bash -c "exec 9< '$R/usr/bin/bionicbox'; mount -t tmpfs -o $1 tmpfs $S && cat <&9 > $S/bionicbox && chmod 755 $S/bionicbox || exit 9
		$S/bionicbox initrc --check; rc=\$?; echo \"left: \$(ls $S | tr '\\n' ' ')\$(grep -c root.check /proc/self/mountinfo)\"; exit \$rc" > "$S/o" 2>&1; rc=$?
}
phone nosuid,nodev,noatime
check "71 all of it holds: exit $rc" test "$rc" = 0
check "71 by the kernel alone" has "[+] and by the kernel alone, from a mount of the system's own"
check "71 nothing left" has "left: bionicbox 0"
