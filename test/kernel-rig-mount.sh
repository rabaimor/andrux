# kernel-rig-mount.sh: kernel-rig.sh's case 80, the root mounted onto itself
# under a running system, as an upgrade asks by initrc --own-mount, and all of it
# taken off again when the phone goes down; sourced inside its sandbox. The case
# has a view of the mounts and a process 1 of its own, where the root is a plain
# folder on a nosuid mount, as on a phone's /data, run a RAM folder in it, and a
# program stands in the tree since before.
k=/tmp/kernel-rig-80
rm -rf "$k"; mkdir -p "$k"; cp "$S/out/sud-ids" "$R/usr/bin/bionicbox" "$k/"
cat > "$k/in" << 'EOF'
umount -l "$R"; mount -t tmpfs -o mode=755,nosuid,nodev tmpfs "$S" || exit 9
mkdir -p "$R/usr/bin" "$R/run" "$R/etc"; cp "$k/bionicbox" "$R/usr/bin/"; cp "$k/sud-ids" "$R/usr/bin/su"; chmod 4755 "$R/usr/bin/su"
mount -t tmpfs -o nosuid,nodev tmpfs "$R/run"; echo kept > "$R/run/file"
at() { awk -v p="$1" '$5 == p { n++ } END { print n + 0 }' /proc/self/mountinfo; }
su() { echo "$1: $(timeout 9 setpriv --reuid 2000 --regid 2000 --clear-groups "$R/usr/bin/su" | grep '^ids ')"; }
(cd "$R/usr/bin" && exec sleep 60) & before=$!
su before
"$R/usr/bin/bionicbox" initrc --own-mount; echo "own-mount $?"
su after
echo "a file in run: $(cat "$R/run/file"); mounts: root $(at "$R"), run $(at "$R/run")"
echo more > "$R/run/file"; echo "the program of before sees: $(cat "/proc/$before/cwd/../../run/file")"
"$R/usr/bin/bionicbox" initrc --own-mount; echo "once more $?, root $(at "$R")"
setpriv --reuid 2000 --regid 2000 --clear-groups "$R/usr/bin/bionicbox" initrc --own-mount; echo "uid 2000 $?"
# the phone goes down, its dinit ended at once
mkdir -p "$R/run/android/metadata/bootstat"; printf '%s\n' '#!/usr/bin/sh' 'exit 0' > "$R/usr/bin/dinitctl"; chmod 755 "$R/usr/bin/dinitctl"
"$R/usr/bin/bionicbox" initrc --phone-down 2> "$S/err" & sleep 0.5
echo reboot > "$R/run/android/metadata/bootstat/persist.sys.boot.reason"; sleep 1
echo "gone: root $(at "$R"), run $(at "$R/run")"; grep 'could not' "$S/err"
kill $before
EOF
env R="$R" S="$S" k="$k" unshare --mount --pid --fork --mount-proc bash "$k/in" > "$S/o" 2>&1; rc=$?
check "80 before: a user's setuid start gains nothing" has "before: ids 2000 2000 2000 / 2000 2000 2000"
check "80 the root made a mount of its own while it runs" has "own-mount 0"
check "80 then the kernel starts it: real 2000, effective and saved 0" has "after: ids 2000 0 0 / 2000 2000 2000"
check "80 run came along, one RAM folder by both ways" eval 'has "a file in run: kept; mounts: root 1, run 2" && has "the program of before sees: more"'
check "80 asked for once more: left as it is" has "once more 0, root 1"
check "80 as root alone" has "uid 2000 1"
check "80 the phone goes down: each mount taken off, on either side" eval 'has "gone: root 0, run 0" && hasnt "could not"'
rm -rf "$k"
