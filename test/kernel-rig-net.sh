# kernel-rig-net.sh: kernel-rig.sh's cases of the kernel's network after af
# stop, 58 to 60, 70 and 83, in the sandbox's own network namespace: netd's rules put in
# by iproute2 as a phone held them on 2026-12-22, then taken out by the
# program through rtnetlink; the model is what the kernel itself had there at
# the start. Sourced inside the sandbox. No Android runs here, so the stop has
# no service to stop; its settings and lists are enter-rig-android.sh's.
netd_rules() { # as netd leaves them for IP version $1, users' numbers made up
	local u m
	ip "$1" rule add pref 10000 fwmark 0xc0000/0xd0000 lookup 99
	ip "$1" rule add pref 11000 iif lo oif wlan0 uidrange 0-0 lookup 1023
	for m in '15040 0x10034/0x1ffff' '22040 0x34/0x1ffff' '30040 0x0/0xffff'; do
		for u in 10109 10255 10273 10309; do ip "$1" rule add pref ${m% *} fwmark ${m#* } iif lo uidrange $u-$u unreachable; done
	done
	ip "$1" rule add pref 16000 fwmark 0x10063/0x1ffff iif lo lookup 97
	ip "$1" rule add pref 17000 iif lo oif wlan0 lookup 1023
	ip "$1" rule add pref 18000 fwmark 0x0/0x10000 lookup 99
	ip "$1" rule add pref 31000 fwmark 0x0/0xffff iif lo lookup 1023
	ip "$1" rule add pref 32000 unreachable
	ip "$1" rule del pref 32766
	[ "$1" = -6 ] || ip "$1" rule del pref 32767
}
# no bpf filesystem of the machine's, whose maps this root may not even look for
mount -t tmpfs tmpfs /sys/fs/bpf || bad "60 a bpf folder of the sandbox's own"
seen() { ip -d -4 rule > "$S/$1.4"; ip -d -6 rule > "$S/$1.6"; }
ln -sf bionicbox "$R/usr/bin/af"
# the file that names what stays, as shipped: without one af stops nothing
cp "$HERE/tree/etc/solo.conf" "$R/etc/solo.conf"
seen model
netd_rules -4
netd_rules -6
seen netd
"$R/usr/bin/af" stop --stay > "$S/o" 2>&1
rc=$?
seen after
check "58 the rules of netd were in place: 19 of 20 for each" [ "$(wc -l < "$S/netd.4") $(wc -l < "$S/netd.6")" = "20 20" ]
check "58 after the stop each rule as the kernel had it at first: $(cat "$S/after.4" "$S/after.6" | tr '\n\t' '  ')" cmp -s "$S/model.4" "$S/after.4"
check "58 IPv6 too" cmp -s "$S/model.6" "$S/after.6"
check "58 said" has "[+] the kernel's network as Linux has it: 19 of Android's routing rules out for IPv4, 19 of Android's routing rules out for IPv6"
check "58 the stop goes on, 0" [ "$rc" = 0 ]
"$R/usr/bin/af" start > "$S/o" 2>&1

# 59. A rule of the tree's own beside netd's, and one below and one past its
# range: they stay, to the byte.
for v in -4 -6; do
	ip $v rule add pref 5210 fwmark 0x80000/0xff0000 lookup main
	ip $v rule add pref 9999 from all lookup 77
	ip $v rule add pref 32001 from all lookup 78
done
seen model
netd_rules -4
netd_rules -6
"$R/usr/bin/af" stop --stay > "$S/o" 2>&1
rc=$?
seen after
check "59 the stop goes on, 0, and netd's own go" has "19 of Android's routing rules out for IPv4"
check "59 rules outside netd's range stay" cmp -s "$S/model.4" "$S/after.4"
check "59 IPv6 too" cmp -s "$S/model.6" "$S/after.6"
"$R/usr/bin/af" start > "$S/o" 2>&1

# 60. Nothing of netd's there: nothing changed, nothing said.
"$R/usr/bin/af" stop --stay > "$S/o" 2>&1
rc=$?
seen after
check "60 the stop goes on, 0" [ "$rc" = 0 ]
check "60 nothing to do, nothing changed" cmp -s "$S/model.4" "$S/after.4"
check "60 and nothing said of it" hasnt "the kernel's network"
"$R/usr/bin/af" start > "$S/o" 2>&1
for v in -4 -6; do for p in 5210 9999 32001; do ip $v rule del pref $p; done; done

# 70. A dead link's old addresses, a second one of the same network with them,
# and a cable on that network: before, its router is asked for on the dead link;
# after, on the cable. A dead link netd never ran keeps its address, and so does
# netd's own that stands.
mount -t sysfs sysfs /sys || bad "70 a /sys of the sandbox's own"
for i in wlan0 eth0 eth1 rmnet8; do ip link add $i type veth peer name "far-$i"; ip link set $i up; ip link set "far-$i" up; done
echo 0 > /proc/sys/net/ipv4/conf/wlan0/promote_secondaries
ip addr add 192.0.2.20/24 dev wlan0
ip addr add 192.0.2.30/24 dev wlan0
ip addr add 10.9.0.2/8 dev wlan0
ip addr add 192.0.2.21/24 dev eth0
ip addr add 203.0.113.1/24 dev eth1
ip addr add 198.51.100.1/24 dev rmnet8
for i in wlan0 eth1; do ip link set "far-$i" down; n=0; while [ "$(cat /sys/class/net/$i/carrier)" != 0 ] && [ $n -lt 50 ]; do sleep 0.1; n=$((n + 1)); done; done
netd_rules -4
ip rule add pref 17000 iif lo oif rmnet8 lookup 1024
check "70 before, the cable's router is asked for on the dead link: $(ip route show table main 192.0.2.0/24 | head -n 1)" eval 'ip route show table main 192.0.2.0/24 | head -n 1 | grep -q "dev wlan0"'
"$R/usr/bin/af" stop --stay > "$S/o" 2>&1
rc=$?
check "70 the stop goes on, 0" [ "$rc" = 0 ]
check "70 none left on wlan0: $(ip -4 -o addr show dev wlan0)" [ -z "$(ip -4 -o addr show dev wlan0)" ]
check "70 the router is asked for on the cable: $(ip route get 192.0.2.1 | head -n 1)" eval 'ip route get 192.0.2.1 | grep -q "dev eth0 src 192.0.2.21"'
check "70 every other address there" [ "$(ip -4 -o addr show | grep -c 'eth0 .*192.0.2.21/24\|eth1 .*203.0.113.1/24\|rmnet8 .*198.51.100.1/24')" = 3 ]
check "70 said, wlan0 alone: $(grep 'as Linux has it' "$S/o")" has "the old address off wlan0, which has no link"
check "70 and nothing refused" hasnt "not as Linux has it"
"$R/usr/bin/af" start > "$S/o" 2>&1

# 83. IPv4's way out, in the table of Android's default network: in main after
# the stop, whole, never another table's, never one over a dead link.
ip route add default dev rmnet8 table 1024
ip route add default via 192.0.2.1 dev eth0 mtu 1400 table 1023
ip rule add pref 21000 fwmark 0x0/0xffff iif lo uidrange 10100-10100 lookup 1024
netd_rules -4
"$R/usr/bin/af" stop --stay > "$S/o" 2>&1
rc=$?
check "83 the stop goes on, 0" [ "$rc" = 0 ]
check "83 one way out in main, as Android had it: $(ip -4 route show table main default | tr '\n' ';')" [ "$(ip -4 route show table main default | sed 's/ *$//')" = "default via 192.0.2.1 dev eth0 mtu 1400" ]
check "83 an address beyond goes by it" eval 'ip route get 203.0.114.9 | grep -q "via 192.0.2.1 dev eth0"'
check "83 said" has "IPv4's default route into the main table"
"$R/usr/bin/af" start > "$S/o" 2>&1
ip route del default table main
netd_rules -4
ip link set far-eth0 down; n=0; while [ "$(cat /sys/class/net/eth0/carrier)" != 0 ] && [ $n -lt 50 ]; do sleep 0.1; n=$((n + 1)); done
"$R/usr/bin/af" stop --stay > "$S/o" 2>&1
check "83 over a dead link none: $(ip -4 route show table main default)" [ -z "$(ip -4 route show table main default)" ]
check "83 and nothing refused" hasnt "not as Linux has it"
"$R/usr/bin/af" start > "$S/o" 2>&1
for i in wlan0 eth0 eth1 rmnet8; do ip link del $i; done
umount /sys
