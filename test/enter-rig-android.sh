# enter-rig-android.sh: enter-rig.sh's cases of af, Android's userspace
# stopped and started: 50 to 60, 73 and 77; sourced by it after the others.
#
# init is a file, props, a line NAME=VALUE each, which the stand-in setprop
# changes as init would: zygote stopped takes its child system_server with
# it and, as Android's own stop, leaves the boot animation running. Two
# watchdog devices are held open in the rig's /proc: /dev/watchdog0 by
# init's watchdogd, which stays, /dev/watchdog1 by system_server. The
# program's waits run twenty times as fast in this build. The kernel's
# routing rules are the files rules4 and rules6, a line each as ip rule
# prints it, two of netd's among them; the real ones are kernel-rig-net.sh's.
STOPPED='zygote zygote_secondary audioserver surfaceflinger netd horae lmkd logd sec-thermal-1-0 vendor.ThermalGuard vendor.wifi_hal hwservicemanager '
afstand() {
	local s
	LISTS=$RIG/sys/fs/bpf/netd_shared/map_netd_configuration_map
	PROG=af
	/usr/bin/ln -s bionicbox "$R/usr/bin/af"
	/usr/bin/mkdir -p "$RIG/system/etc/init/hw" "$RIG/vendor/etc/init" "$RIG/apex/com.android.net/etc" "$RIG/apex/com.android.net@34/etc"
	echo 11111111-2222-3333-4444-555555555555 > "$RIG/proc/sys/kernel/random/boot_id"
	printf '%s\n' 'on early-init' '    start ueventd' 'service ueventd /system/bin/ueventd' '    critical' \
		'service lmkd /system/bin/lmkd' '    class core' '    critical' \
		'service zygote /system/bin/app_process64 -Xzygote /system/bin' '    critical window=0 target=zygote-fatal' \
		'service logd /system/bin/logd' '    class main' 'on property:sys.boot_completed=1' '    critical is no word of a service here' \
		'on post-fs-data' '    load_exports /data/system/environ/classpath' \
		'service watchdogd /system/bin/watchdogd 10 20' '    class core' > "$RIG/system/etc/init/hw/init.rc"
	printf '%s\n' 'service sec-thermal-1-0 /vendor/bin/hw/maker.thermal@1.0-service' '    class hal' \
		'service vendor.wifi_hal /vendor/bin/hw/wifi' '    class hal' > "$RIG/vendor/etc/init/maker.rc"
	printf '%s\n' 'service bpfd /apex/com.android.net/bin/bpfd' '    reboot_on_failure reboot,bpfd-failed' > "$RIG/apex/com.android.net/etc/bpfd.rc"
	# a versioned folder is the same package mounted a second time: init reads the plain one
	printf '%s\n' 'service logd /system/bin/logd' '    critical' > "$RIG/apex/com.android.net@34/etc/old.rc"
	for s in adbd audioserver bpfd horae hwservicemanager lmkd logd netd sec-thermal-1-0 servicemanager surfaceflinger ueventd \
		vendor.ThermalGuard vendor.wifi_hal vold watchdogd zygote zygote_secondary; do echo "init.svc.$s=running"; done > "$RIG/props"
	printf '%s\n' 'init.svc.bootanim=stopped' 'init.svc.apexd=stopped' 'ro.product.model=rig' >> "$RIG/props"
	# the kernel's network as netd leaves it, and a rule of the tree's own, a VPN's
	printf '%s\n' '0:	from all lookup local' '5210:	from all fwmark 0x80000/0xff0000 lookup main' '10000:	from all fwmark 0xc0000/0xd0000 lookup 99' '32000:	from all unreachable' | /usr/bin/tee "$RIG/rules4" > "$RIG/rules6"
	/usr/bin/mkdir -p "$RIG/proc/sys/net/ipv6/conf/all" "$RIG/proc/sys/net/ipv6/conf/default" "$RIG/proc/sys/net/ipv6/conf/wlan0" "$RIG/proc/sys/net/ipv6/conf/lo" "${LISTS%/*}"
	echo 0 > "$RIG/proc/sys/net/ipv6/conf/all/accept_ra_rt_table"
	echo -1000 | /usr/bin/tee "$RIG/proc/sys/net/ipv6/conf/default/accept_ra_rt_table" > "$RIG/proc/sys/net/ipv6/conf/wlan0/accept_ra_rt_table"
	for s in default lo; do echo 0 > "$RIG/proc/sys/net/ipv6/conf/$s/disable_ipv6"; done
	echo 1 > "$RIG/proc/sys/net/ipv6/conf/all/disable_ipv6"
	/usr/bin/mkdir -p "$RIG/proc/sys/net/ipv6/conf/rmnet9"
	echo -1000 | /usr/bin/tee "$RIG/proc/sys/net/ipv6/conf/rmnet9/accept_ra_rt_table" > "$RIG/proc/sys/net/ipv6/conf/lo/accept_ra_rt_table"
	echo 1 > "$RIG/proc/sys/net/ipv6/conf/rmnet9/disable_ipv6"
	echo 0 > "$RIG/proc/sys/net/ipv6/conf/wlan0/disable_ipv6"
	echo '0 528' > "$LISTS"
	proc 300 /system/bin/watchdogd /dev/watchdog0 '0::/uid_0/pid_300'
	proc 701 system_server /dev/watchdog1 '0::/uid_0/pid_700'
	# a service's process as Android 16 has it, its group under system/
	proc 310 /system/bin/vold /dev/null '0::/system/uid_0/pid_310'
	standin setprop 'case $1 in ctl.stop) s=stopped ;; ctl.start) s=running ;; *) exit 1 ;; esac
[ ! -e "$RIG/refuse-$2" ] || exit 1
/usr/bin/sed -i "s/^init\.svc\.$2=.*/init.svc.$2=$s/" "$RIG/props"
if [ "$2 $s" = "zygote stopped" ]; then
	/usr/bin/sed -i "s/^init\.svc\.bootanim=.*/init.svc.bootanim=running/" "$RIG/props"
	[ -e "$RIG/holder-stays" ] || /usr/bin/rm -rf "$RIG/proc/700" "$RIG/proc/701"
fi
exit 0'
	standin --list 'echo sh; [ -e "$RIG/no-applet" ] || echo watchdog'
	# the feeder: the device open, its command line and program as busybox's
	standin watchdog 'echo "watchdog $*" >> "$RIG/log"; [ ! -e "$RIG/no-feeder" ] || exit 1
p=$RIG/proc/$$; /usr/bin/mkdir -p "$p/fd"; /usr/bin/ln -s "$RIG/root/usr/bin/busybox" "$p/exe"
printf "busybox\0watchdog\0-F\0%s\0" "$2" > "$p/cmdline"; echo "0::/" > "$p/cgroup"; : > "$p/ours"; /usr/bin/ln -s "$2" "$p/fd/3"
exec /usr/bin/sleep 60'
	# a signal reaches the rig's own feeder alone; any other process is only made up
	standin kill '[ ! -e "$RIG/proc/$2/ours" ] || /usr/bin/kill "$1" "$2"; /usr/bin/rm -rf "$RIG/proc/$2"'
}
# proc <pid> <program> <device held> <cgroup line>: a process as the kernel shows it
proc() {
	/usr/bin/mkdir -p "$RIG/proc/$1/fd"
	printf '%s\0' "$2" > "$RIG/proc/$1/cmdline"
	echo "${2##*/}" > "$RIG/proc/$1/comm"
	echo "$4" > "$RIG/proc/$1/cgroup"
	/usr/bin/ln -s /dev/null "$RIG/proc/$1/fd/0"
	/usr/bin/ln -s "$3" "$RIG/proc/$1/fd/9"
}
prefs() { /usr/bin/cut -d: -f1 "$RIG/rules$1" | /usr/bin/sort -n | /usr/bin/tr '\n' ' '; }
asked() { /usr/bin/grep "^setprop ctl.$1 " "$RIG/log" | /usr/bin/cut -d' ' -f3 | /usr/bin/tr '\n' ' '; }
feeders() { /usr/bin/grep -c '^watchdog ' "$RIG/log"; }
afend() {
	local p
	for p in "$RIG"/proc/[0-9]*/ours; do [ ! -e "$p" ] || { p=${p%/ours}; /usr/bin/kill "${p##*/}" 2>/dev/null; }; done
}

# 50. stop --guide, by anyone: the plan and each kept service's why.
if run_case 50; then
	afstand
	door init 2000 stop --guide
	want "exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "Android's own stop's services first, then the rest: $(/usr/bin/grep NAME "$RIG/out")" has "$RIG/out" "for each of: ${STOPPED% }"
	want "the count" has "$RIG/out" "init runs 18 services; a stop asks init for 12 of them"
	want "the shipped file's five and one that can't go: $(/usr/bin/grep 'services stay' "$RIG/out")" exact "$RIG/out" "[*] 6 services stay, by $R/etc/solo.conf: adbd bpfd ueventd vold watchdogd servicemanager"
	want "that one, an APEX's reboot_on_failure, said" exact "$RIG/out" "[!] stays though $R/etc/solo.conf does not name it, since init would restart the phone on its end: bpfd"
	want "every name of the shipped file runs here" hasnt "$RIG/out" "not running here"
	want "what init hides from others is said" has "$RIG/out" "[!] not run as root: init shows some of its services to root alone"
	want "nothing asked of init" hasnt "$RIG/log" "setprop"
	/usr/bin/cp "$RIG/out" "$RIG/guide"
	door init 2000 stop
	want "a stop as root only" [ "$rc" = 1 ]
	want "still nothing asked" hasnt "$RIG/log" "setprop"
	want "the guide says the kernel's network, by hand" has "$RIG/guide" "    ip rule del pref N, for each N from 10000 to 32000"
	want "and no rule touched" [ "$(prefs 4)|$(prefs 6)" = "0 5210 10000 32000 |0 5210 10000 32000 " ]
fi

# 51. stop --stay, then start: the order there and back, the watchdog fed
# between, the record.
if run_case 51; then
	afstand
	echo 200 > "$RIG/proc/self/oom_score_adj"
	door init 0 stop --stay
	want "exit 0, got $rc: $(/usr/bin/tail -3 "$RIG/out")" [ "$rc" = 0 ]
	want "asked in the plan's order, then the boot animation: $(asked stop)" [ "$(asked stop)" = "${STOPPED}bootanim " ]
	want "storage runs on" exact "$RIG/props" "init.svc.vold=running"
	want "system_server's watchdog fed" exact "$RIG/log" "watchdog -F /dev/watchdog1"
	want "init's own left with watchdogd" [ "$(feeders)" = 1 ]
	want "said" has "$RIG/out" "[+] /dev/watchdog1: its holder gone, fed by busybox's watchdog, process "
	want "the record: the twelve, in order" [ "$(/usr/bin/sed -n '/^feed /,$p' "$R/run/android/stopped" | /usr/bin/tail -n +2 | /usr/bin/tr '\n' ' ')" = "$STOPPED" ]
	want "with its feeder" [ "$(/usr/bin/grep -c '^feed [0-9]' "$R/run/android/stopped")" = 1 ]
	want "nobody in the shared storage: nothing said of it" hasnt "$RIG/out" "/sdcard"
	fed=$(/usr/bin/sed -n 's/^feed //p' "$R/run/android/stopped")
	want "the feeder lives" [ -e "$RIG/proc/$fed/ours" ]
	want "the kernel's rules as Linux has them, the VPN's own left: $(prefs 4) | $(prefs 6)" [ "$(prefs 4)|$(prefs 6)" = "0 5210 32766 32767 |0 5210 32766 " ]
	want "a router's IPv6 routes to main, everywhere: $(/usr/bin/cat "$RIG"/proc/sys/net/ipv6/conf/*/accept_ra_rt_table | /usr/bin/tr '\n' ' ')" [ "$(/usr/bin/cat "$RIG"/proc/sys/net/ipv6/conf/*/accept_ra_rt_table | /usr/bin/tr -d '\n')" = 00000 ]
	want "IPv6 started afresh where Android had set it apart, never for all, default or lo, and on where it was off: $(/usr/bin/grep disable_ipv6 "$RIG/log" | /usr/bin/tr '\n' ';')" [ "$(/usr/bin/grep 'disable_ipv6' "$RIG/log" | /usr/bin/tr '\n' ';')" = "echo 0 > rmnet9/disable_ipv6;echo 1 > wlan0/disable_ipv6;echo 0 > wlan0/disable_ipv6;" ]
	want "after its table was set" [ "$(/usr/bin/grep '> wlan0/' "$RIG/log" | /usr/bin/head -n 1)" = "echo 0 > wlan0/accept_ra_rt_table" ]
	want "no firewall list on: $(/usr/bin/cat "$LISTS")" [ "$(/usr/bin/cat "$LISTS")" = "0 0" ]
	want "all of it said in one line" exact "$RIG/out" "[+] the kernel's network as Linux has it: 2 of Android's routing rules out for IPv4, 2 of Android's routing rules out for IPv6, a router's IPv6 routes into the main table, IPv6 on for rmnet9, Android's firewall lists off"
	want "after netd's stop" [ "$(/usr/bin/grep '^setprop ctl.stop netd\|^ip rule' "$RIG/log" | /usr/bin/head -n 1)" = "setprop ctl.stop netd" ]
	want "kept from the OOM killer" [ "$(/usr/bin/cat "$RIG/proc/self/oom_score_adj")" = -1000 ]
	PROG=enter door init 0 root -c 'echo "$ANDROID_ROOT $BOOTCLASSPATH"'
	want "a session while zygote is stopped has Android's variables: $(/usr/bin/cat "$RIG/out")" exact "$RIG/out" "/system /apex/a.jar:/apex/b.jar"
	want "and says nothing" [ ! -s "$RIG/err" ]
	: > "$RIG/log"
	door init 0 stop --stay
	want "a second stop asks nothing" hasnt "$RIG/log" "setprop"
	door init 0 start
	want "start: exit 0, got $rc: $(/usr/bin/tail -3 "$RIG/out")" [ "$rc" = 0 ]
	want "the feeder ended by SIGTERM first" [ "$(/usr/bin/grep '^setprop \|^kill ' "$RIG/log" | /usr/bin/head -n 1)" = "kill -15 $fed" ]
	want "every service back, in reverse: $(asked start)" [ "$(asked start)" = "hwservicemanager vendor.wifi_hal vendor.ThermalGuard sec-thermal-1-0 logd lmkd horae netd surfaceflinger audioserver zygote_secondary zygote " ]
	want "the record gone: $(/usr/bin/ls "$R/run/android")" [ "$(/usr/bin/ls "$R/run/android" | /usr/bin/tr '\n' ' ')" = "last lock " ]
	door init 0
	want "the state names the last start, by hand" has "$RIG/out" "[*] last: Android started again by hand, at "
	afend
fi

# 52. A busybox with no watchdog applet: refused before anything stops.
if run_case 52; then
	afstand
	: > "$RIG/no-applet"
	door init 0 stop --stay
	want "exit 1" [ "$rc" = 1 ]
	want "said, by the device" has "$RIG/out" "/dev/watchdog1 is fed by a process the stop may take"
	want "init's own device is no reason" hasnt "$RIG/out" "/dev/watchdog0"
	want "nothing asked of init" hasnt "$RIG/log" "setprop"
	want "no record" [ ! -e "$R/run/android/stopped" ]
fi

# 53. A holder that lives on: named, and nothing started beside it.
if run_case 53; then
	afstand
	: > "$RIG/holder-stays"
	door init 0 stop --stay
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "named" exact "$RIG/out" "[*] /dev/watchdog1: still held by process 701, which goes on feeding it"
	want "no feeder" [ "$(feeders)" = 0 ]
fi

# 54. stop -f: a process outside init's services killed, and the watchdog
# it alone held fed after it; init's own services' processes left.
if run_case 54; then
	afstand
	proc 555 /data/local/tmp/strange /dev/watchdog2 '0::/'
	door init 0 stop -f --stay
	want "exit 0, got $rc: $(/usr/bin/tail -3 "$RIG/out")" [ "$rc" = 0 ]
	want "killed" exact "$RIG/log" "kill -9 555"
	want "its watchdog fed" exact "$RIG/log" "watchdog -F /dev/watchdog2"
	want "after the kill" [ "$(/usr/bin/grep '^kill -9 555$\|^watchdog ' "$RIG/log" | /usr/bin/head -n 1)" = "kill -9 555" ]
	want "init's watchdogd not touched" [ -e "$RIG/proc/300/cmdline" ]
	want "nor a kept service's process on Android 16" [ -e "$RIG/proc/310/cmdline" ]
	afend
fi

# 56. No feeder comes up, and a service init refuses to stop: both said.
if run_case 56; then
	afstand
	: > "$RIG/no-feeder"
	: > "$RIG/refuse-logd"
	door init 0 stop --stay
	want "exit 1, got $rc" [ "$rc" = 1 ]
	want "the restart to come is said" has "$RIG/out" "[-] /dev/watchdog1: no feeder started; the kernel restarts the phone"
	want "init's refusal is said" has "$RIG/out" "init refused ctl.stop for logd"
	want "what was refused is not on record" hasnt "$R/run/android/stopped" "logd"
fi

# 57. One stop or start at a time: while another holds the lock, a second says
# for whom it waits and does nothing; then it goes on.
for verb in stop start; do
	run_case 57 || continue
	afstand
	/usr/bin/mkdir -p "$R/run/android"
	/usr/bin/python3 -I -c 'import fcntl, sys, time
f = open(sys.argv[1], "w"); fcntl.lockf(f, fcntl.LOCK_EX); open(sys.argv[2], "w").close(); time.sleep(0.7)
open(sys.argv[3], "a").write("the first is done\n")' "$R/run/android/lock" "$RIG/held" "$RIG/log" &
	first=$!
	while [ ! -e "$RIG/held" ]; do /usr/bin/sleep 0.02; done
	if [ "$verb" = stop ]; then door init 0 stop --stay; else door init 0 start; fi
	want "$verb: exit 0, got $rc" [ "$rc" = 0 ]
	want "$verb: whom it waits for" exact "$RIG/out" "[*] another stop or start is at work, process $first: this one goes on after it"
	want "$verb: nothing asked of init before" [ "$(/usr/bin/grep '^setprop \|^the first' "$RIG/log" | /usr/bin/head -n 1)" = "the first is done" ]
	wait "$first"
	afend
done

# 58. netd that init refuses to stop: its rules, its settings and its lists
# stay, and that is said.
if run_case 58; then
	afstand
	: > "$RIG/refuse-netd"
	door init 0 stop --stay
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "said" has "$RIG/out" "[!] netd still runs: the kernel's network stays as Android has it"
	want "no rule touched" [ "$(prefs 4)|$(prefs 6)" = "0 5210 10000 32000 |0 5210 10000 32000 " ]
	want "no setting" [ "$(/usr/bin/cat "$RIG/proc/sys/net/ipv6/conf/wlan0/accept_ra_rt_table")" = -1000 ]
	want "no list" [ "$(/usr/bin/cat "$LISTS")" = "0 528" ]
	afend
fi

# 59. A kernel that refuses each change: every one said with its reason, the
# rest done, the stop itself whole.
if run_case 59; then
	afstand
	: > "$RIG/refuse-rules"
	: > "$RIG/refuse-bpf"
	door init 0 stop --stay
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "the rules of IPv4" has "$RIG/out" "[!] the kernel's network, not as Linux has it: IPv4's routing rules: Operation not permitted"
	want "of IPv6" has "$RIG/out" "[!] the kernel's network, not as Linux has it: IPv6's routing rules: Operation not permitted"
	want "the lists, once" [ "$(lines "$RIG/out" "[!] the kernel's network, not as Linux has it: Android's firewall lists: Operation not permitted")" = 1 ]
	want "what went right is said alone" exact "$RIG/out" "[+] the kernel's network as Linux has it: a router's IPv6 routes into the main table, IPv6 on for rmnet9"
	want "the watchdog fed after it" exact "$RIG/log" "watchdog -F /dev/watchdog1"
	afend
fi

# 60. Android 10 to 12, whose lists' word is entry 1 of a map in another
# place, on a kernel that has Linux's rules already and no setting of
# Android's: the one entry written, no rule put in twice.
if run_case 60; then
	afstand
	/usr/bin/rm -rf "${LISTS%/*}" "$RIG"/proc/sys/net/ipv6/conf/*/accept_ra_rt_table
	echo '1 528' > "$RIG/sys/fs/bpf/map_netd_configuration_map"
	printf '%s\n' '0:	from all lookup local' '32766:	from all lookup main' '32767:	from all lookup default' > "$RIG/rules4"
	printf '%s\n' '0:	from all lookup local' '32766:	from all lookup main' > "$RIG/rules6"
	door init 0 stop --stay
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "entry 1 of its map: $(/usr/bin/cat "$RIG/sys/fs/bpf/map_netd_configuration_map")" [ "$(/usr/bin/cat "$RIG/sys/fs/bpf/map_netd_configuration_map")" = "1 0" ]
	want "no rule touched" hasnt "$RIG/log" "ip "
	want "only that said" exact "$RIG/out" "[+] the kernel's network as Linux has it: IPv6 on for rmnet9, Android's firewall lists off"
	afend
fi

# 77. The addresses Android leaves: gone where netd's rules name the interface
# and its link is dead; kept on a link that stands, on one netd never ran, and
# on one that only a rule of the tree's own names.
if run_case 77; then
	afstand
	printf '%s\n' '6000:	from all iif lo oif tun0 lookup 52' '11000:	from all iif lo oif wlan0 lookup 1016' '17000:	from all iif lo oif wlan0 lookup 1016' '17000:	from all iif lo oif rmnet9 lookup 1009' >> "$RIG/rules4"
	for s in wlan0:0 rmnet9:1 eth0:0 tun0:0; do /usr/bin/mkdir -p "$RIG/sys/class/net/${s%:*}"; echo "${s#*:}" > "$RIG/sys/class/net/${s%:*}/carrier"; done
	printf '%s\n' 'wlan0 192.0.2.20/24' 'rmnet9 198.51.100.9/32' 'wlan0 192.0.2.30/24' 'eth0 192.0.2.40/24' 'tun0 203.0.113.4/32' > "$RIG/addr4"
	/usr/bin/cp "$RIG/addr4" "$RIG/addr4.was"
	: > "$RIG/refuse-addr"
	door init 0 stop --stay
	want "refused: exit 0, got $rc" [ "$rc" = 0 ]
	want "and said" has "$RIG/out" "[!] the kernel's network, not as Linux has it: wlan0's old address: Operation not permitted"
	door init 0 start
	/usr/bin/rm "$RIG/refuse-addr"
	printf '%s\n' '17000:	from all iif lo oif wlan0 lookup 1016' '17000:	from all iif lo oif rmnet9 lookup 1009' >> "$RIG/rules4"
	door init 0 stop --stay
	want "wlan0's two gone, every other one there: $(/usr/bin/tr '\n' ';' < "$RIG/addr4")" [ "$(/usr/bin/cat "$RIG/addr4")" = "$(/usr/bin/grep -v wlan0 "$RIG/addr4.was")" ]
	want "said once" [ "$(lines "$RIG/out" "[+] the kernel's network as Linux has it: 2 of Android's routing rules out for IPv4, the old address off wlan0, which has no link")" = 1 ]
	afend
fi

# 73. With no word: what Android does now, not only what the record holds:
# running, stopped by another's hand, not started yet.
if run_case 73; then
	afstand
	door init 0
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "running" exact "$RIG/out" "[*] Android runs: no stop of this boot on record"
	/usr/bin/sed -i 's/^\(init\.svc\.\(zygote\|surfaceflinger\)\)=.*/\1=stopped/' "$RIG/props"
	door init 0
	want "stopped by another" exact "$RIG/out" "[!] Android is stopped, though by no stop on record: zygote surfaceflinger; start brings them back"
	door init 0 start
	want "start brings back those two alone: $(asked start)" [ "$(asked start)" = "surfaceflinger zygote " ]
	/usr/bin/sed -i '/^init\.svc\./d' "$RIG/props"
	door init 0
	want "not started yet" exact "$RIG/out" "[*] Android has not started in this boot"
	afend
fi
