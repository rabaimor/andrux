# kernel-rig-restart.sh: kernel-rig.sh's cases 64 to 68, a restart of the
# phone heard by sud (cmd/sud/restart.rs), sourced inside its sandbox; its
# helpers are kernel-rig.sh's. inotify and poll are this machine's kernel's
# own. A stand-in: the tree's run/sud/android, for Android's folders and
# properties, written the way its init writes them; and dinitctl, which
# writes its words down.
a=$R/run/sud/android
printf '%s\n' '#!/usr/bin/sh' "echo \"\$*\" >> $S/ctl" > "$R/usr/bin/dinitctl"; chmod 755 "$R/usr/bin/dinitctl"
target 4755
# sud started again with these folders of Android's there, and no word of init's
sudwith() { # sudwith FOLDER...
	kill "$sudpid"; wait "$sudpid" 2>/dev/null
	rm -rf "$a"; mkdir -p "$a"; : > "$S/ctl"; : > "$a/props"
	for d; do mkdir -p "$a/$d"; done
	startsud
}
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

# 65. a restart, as init of Android 11 and later begins one, right after a
# property was kept: told, once
keep; sleep 0.1
word reboot; reason metadata/bootstat/persist.sys.boot.reason
check "65 a restart: dinit told to end the services: '$(told)'" test "$(told)" = "shutdown "
check "65 said" eval 'sudlog | grep -q "the phone goes down, reboot: dinit ends the services"'
keep
check "65 told once, whatever comes after: '$(told)'" test "$(told)" = "shutdown "
check "65 sud serves on until dinit ends it" starts

# 66. each folder alone, as Android 8, 9 and 10, and 11 on write
for f in data/misc/reboot/last_reboot_reason data/property/persistent_properties metadata/bootstat/persist.sys.boot.reason; do
	sudwith "${f%/*}"
	word shutdown,userrequested
	case $f in *persistent*) keep ;; *) reason "$f" ;; esac
	check "66 heard by /${f%/*} alone: '$(told)'" test "$(told)" = "shutdown "
done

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
