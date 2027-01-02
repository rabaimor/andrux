# enter-rig-kept.sh: enter-rig.sh's cases of what a stop of Android leaves
# running and what it must not, 55 and 75, and of a package's setuid program
# asked of sud by its name, 76; sourced by it after the others, afstand and
# proc from enter-rig-android.sh.

# 55. The owner's own file: what it names stays, each word but a comment's, by
# its name or its program's; the shipped five taken out go, but the one init
# would restart the phone for; one that does not run said; no file, no stop.
if run_case 55; then
	afstand
	printf '%s\n' '# logd' 'sec-thermal-1-0 lmkd # vendor.wifi_hal' 'watchdogd' '  nosuch' > "$R/etc/solo.conf"
	printf '%s\n' 'service watchdogd-gsi /system/bin/watchdogd 10 20' 'service vold /system/bin/vold' '    reboot_on_failure reboot,vold-failed' > "$RIG/vendor/etc/init/gsi.rc"
	/usr/bin/sed -i 's/^\(init.svc[a-z_]*\).watchdogd=/\1.watchdogd-gsi=/' "$RIG/props"
	door init 2000 stop --guide
	want "the feeder by its program, and no more: $(/usr/bin/grep 'services stay' "$RIG/out")" exact "$RIG/out" "[*] 5 services stay, by $R/etc/solo.conf: bpfd lmkd sec-thermal-1-0 vold watchdogd-gsi"
	want "storage can't go" has "$RIG/out" "on its end: bpfd vold"
	want "one that does not run is said" exact "$RIG/out" "[*] named there and not running here: nosuch"
	door init 0 stop --stay
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "all others go, the managers last: $(asked stop)" [ "$(asked stop)" = "zygote zygote_secondary audioserver surfaceflinger netd adbd horae logd ueventd vendor.ThermalGuard vendor.wifi_hal hwservicemanager servicemanager bootanim " ]
	want "the feeder's device left to it" [ "$(feeders)" = 1 ]
	want "what can't go is said here too" has "$RIG/out" "on its end: bpfd vold"
	want "and what does not run" exact "$RIG/out" "[*] named there and not running here: nosuch"
	afend
	/usr/bin/rm -rf "$R/run/android" "$R/etc/solo.conf"; : > "$RIG/log"
	door init 0 stop --stay
	want "no file: exit 1, got $rc" [ "$rc" = 1 ]
	want "said" has "$RIG/out" "$R/etc/solo.conf, which names what stays, can't be read"
	want "nothing asked of init" hasnt "$RIG/log" "setprop"
	want "no record" [ ! -e "$R/run/android/stopped" ]
fi

# 75. An app Android had frozen outlives zygote: killed, then thawed, so the
# kill reaches it; never what runs by app_process in another's group or in
# none, nor another program that leads a group; and nothing while zygote runs.
if run_case 75; then
	afstand
	echo '40 21 0:30 / /dev/freezer rw - cgroup none rw,freezer' >> "$RIG/views/init.mountinfo"
	/usr/bin/mkdir -p "$RIG/dev/freezer"; : > "$RIG/dev/freezer/cgroup.procs"
	app() { proc "$1" "$2" /dev/null "$4"; /usr/bin/ln -s "$3" "$RIG/proc/$1/exe"; }
	app 801 com.frozen.app /system/bin/app_process64 $'6:freezer:/frozen\n0::/uid_10274/pid_801'
	app 802 com.other.app /system/bin/app_process32 '0::/apps/uid_10275/pid_802'
	app 803 their.daemon /system/bin/app_process64 '0::/uid_10276/pid_800'
	app 804 shizuku_server /system/bin/app_process64 '0::/'
	app 805 vendor.kept /vendor/bin/kept '0::/uid_1000/pid_805'
	# a frozen process dies of a kill only once it is out of the frozen group
	standin kill 'if [ "$2" = 801 ]; then (for i in $(/usr/bin/seq 400); do [ "$(/usr/bin/cat "$RIG/dev/freezer/cgroup.procs")" != 801 ] || { /usr/bin/rm -rf "$RIG/proc/801"; break; }; /usr/bin/sleep 0.005; done) > /dev/null 2>&1 < /dev/null & exit 0; fi
[ ! -e "$RIG/proc/$2/ours" ] || /usr/bin/kill "$1" "$2"; /usr/bin/rm -rf "$RIG/proc/$2"'
	door init 0 stop --stay
	want "exit 0, got $rc: $(/usr/bin/tail -3 "$RIG/out")" [ "$rc" = 0 ]
	want "both ended, said" exact "$RIG/out" "[+] apps that outlived zygote, frozen by Android, ended: 801 com.frozen.app, 802 com.other.app"
	want "those two alone: $(/usr/bin/grep '^kill -9' "$RIG/log" | /usr/bin/tr '\n' ';')" [ "$(/usr/bin/grep '^kill -9' "$RIG/log" | /usr/bin/tr '\n' ';')" = "kill -9 801;kill -9 802;" ]
	afend
	echo zygote >> "$R/etc/solo.conf"
	/usr/bin/rm -rf "$R/run/android"; /usr/bin/sed -i 's/^\(init\.svc\..*\)=stopped/\1=running/' "$RIG/props"
	app 806 com.living.app /system/bin/app_process64 '0::/uid_10277/pid_806'
	door init 0 stop --stay
	want "an owner who keeps zygote keeps its apps" [ -e "$RIG/proc/806/cmdline" ]
	afend
fi

# 76. A stock setuid program in the bin and its stand-in, a link in usr/lib/sud:
# run by the link's name, its words whole; a name with no such link is refused.
if run_case 76; then
	/usr/bin/mkdir -p "$R/usr/lib/sud"
	printf '%s\n' '#!/bin/sh' "echo \"chsh: \$*\" > $RIG/asked" 'exit 7' > "$R/usr/bin/chsh"
	/usr/bin/chmod 4755 "$R/usr/bin/chsh"
	/usr/bin/ln -s ../../bin/bionicbox "$R/usr/lib/sud/chsh"; /usr/bin/ln -s bionicbox "$R/usr/bin/chfn"
	if [ "$(/usr/bin/id -u)" = 0 ]; then
		DOORPATH=$R/usr/lib/sud/chsh door init 0 -s '/a b/sh' bob
		want "started, its exit code handed on, got $rc" [ "$rc" = 7 ]
		want "its words" exact "$RIG/asked" "chsh: -s /a b/sh bob"
	else
		DOORPATH=$R/usr/lib/sud/chsh door init 2000 -s /bin/sh bob
		want "asked of sud, got $rc: $(/usr/bin/cat "$RIG/err")" has "$RIG/err" "chsh: sud does not answer at @"
	fi
	DOORPATH=$R/usr/bin/chfn door init 0
	want "no program there: exit 2, got $rc" [ "$rc" = 2 ]
	want "said" has "$RIG/err" "a name it has no command for"
fi
