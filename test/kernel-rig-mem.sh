# kernel-rig-mem.sh: kernel-rig.sh's cases 61 to 63, an owner's limit on the
# system's memory, by this machine's own kernel, whose groups are cgroup v2's
# one tree, as Android 16's; Android 14's older form was tried on a phone.
# Sourced inside its sandbox; its helpers are kernel-rig.sh's.
#
# The tree is the rig's own scope, its folder mounted where a phone has the
# whole tree. The kernel hands memory on only from a group that holds no
# process itself, so kernel-rig.sh put the rig's into rig-own, one under it.
cgs=/sys/fs/cgroup
mount --bind "$RIG_CG" "$cgs" || bad "61 the scope's own tree at $cgs"
echo -memory > "$cgs/cgroup.subtree_control" 2>/dev/null
limits() { echo "$(cat "$cgs/root/memory.max" 2>&1) $(cat "$cgs/root/memory.swap.max" 2>&1)"; }

# 61. nothing without the line; with it the group, its limits, the session in it
"$R/usr/bin/enter" root -c 'cat /proc/self/cgroup' > "$S/o" 2>&1; rc=$?
check "61 no memory line: no group, the session where its caller is" eval '[ $rc = 0 ] && has "/rig-own" && [ ! -e "$cgs/root" ]'
echo 'memory 96M' > "$R/etc/enter.conf"
"$R/usr/bin/enter" root -c 'cat /proc/self/cgroup' > "$S/o" 2>&1; rc=$?
check "61 with it: the session in the group, no word of a limit that fails" eval '[ $rc = 0 ] && grep -q "/root$" "$S/o" && hasnt "memory limit"'
check "61 its limits, 96 MB and 32 MB of swap: $(limits)" test "$(limits)" = "100663296 33554432"

# 62. a job over the limit: the kernel ends it, the largest, and nothing else
"$R/usr/bin/enter" root -c 'sleep 20 & s=$!; dd if=/dev/zero of=/dev/null bs=200M count=1; echo "dd ended $?"; kill -0 $s && echo "the small one lives"; kill $s' > "$S/o" 2>&1; rc=$?
check "62 a job of 200 MB is ended" has "dd ended 137"
check "62 its session and what is small there go on" eval '[ $rc = 0 ] && has "the small one lives"'
check "62 one process ended: $(sed -n 's/^oom_kill //p' "$cgs/root/memory.events" 2>&1)" test "$(sed -n 's/^oom_kill //p' "$cgs/root/memory.events")" = 1

# 63. a value changed holds from the next session on; without its line again,
# a session where its caller is
echo 'memory 300M' > "$R/etc/enter.conf"
"$R/usr/bin/enter" root -c 'dd if=/dev/zero of=/dev/null bs=200M count=1; echo "dd ended $?"' > "$S/o" 2>&1; rc=$?
check "63 raised: the same job runs to its end, $(limits)" eval 'has "dd ended 0" && [ "$(limits)" = "314572800 104857600" ]'
: > "$R/etc/enter.conf"
"$R/usr/bin/enter" root -c 'cat /proc/self/cgroup' > "$S/o" 2>&1; rc=$?
check "63 the line taken out: the next session in no group" eval '[ $rc = 0 ] && has "/rig-own"'
rmdir "$cgs/root" || bad "63 the group is empty once its sessions ended"
umount "$cgs"
