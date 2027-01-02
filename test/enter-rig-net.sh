# enter-rig-net.sh: enter-rig.sh's cases of the kernel's network after af
# stop: 58 to 60, 77 and 82; sourced by it after enter-rig-android.sh, whose
# afstand sets up the phone they run on.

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

# 82. IPv4's way out, in the table of Android's default network: into main,
# unless main has one; and a refusal said.
if run_case 82; then
	afstand
	printf '%s\n' '21000:	from all fwmark 0x0/0xffff iif lo uidrange 10100-10100 lookup 1009' '31000:	from all fwmark 0x0/0xffff iif lo lookup 1051' >> "$RIG/rules4"
	printf '%s\n' '1009 default dev rmnet9' '1051 default via 192.0.2.1 dev eth0' > "$RIG/routes4"
	: > "$RIG/refuse-routes"
	door init 0 stop --stay
	want "refused: exit 0, got $rc" [ "$rc" = 0 ]
	want "and said" has "$RIG/out" "[!] the kernel's network, not as Linux has it: IPv4's default route: Operation not permitted"
	door init 0 start
	/usr/bin/rm "$RIG/refuse-routes"
	for s in 1 2; do
		printf '%s\n' '31000:	from all fwmark 0x0/0xffff iif lo lookup 1051' >> "$RIG/rules4"
		door init 0 stop --stay
		want "$s: once in main, the default network's own: $(/usr/bin/grep '^main' "$RIG/routes4")" [ "$(/usr/bin/grep '^main' "$RIG/routes4")" = "main default via 192.0.2.1 dev eth0" ]
		if [ $s = 1 ]; then want "said" has "$RIG/out" "IPv4's default route into the main table"; else want "nothing said of one there already" hasnt "$RIG/out" "IPv4's default route"; fi
		door init 0 start
	done
	afend
fi
