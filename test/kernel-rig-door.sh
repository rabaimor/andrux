# kernel-rig-door.sh: kernel-rig.sh's cases 20 to 27, the door, enter, and
# 28, the commands' names, sourced inside its sandbox after the sud cases;
# its helpers are kernel-rig.sh's.

# 20-27. the door, for real: from another view of the mounts into init's, the
# drop with the whole group list and its read-back, the home it makes
init_view=$(readlink /proc/1/ns/mnt)
# another view, as a root shell of an app's or adb's: /mnt there a tmpfs of its own
inview() { unshare --mount --propagation private sh -c 'mount -t tmpfs tmpfs /mnt && touch /mnt/only-here && exec "$@"' sh "$@"; }
mkdir -p "$S/w/kept"; chmod 755 "$S" "$S/w/kept"
inview env FOO=bar TERM=vt220 "$R/usr/bin/enter" --shell "$R/usr/bin/ids-sh" sys -c has /mnt/only-here > "$S/o" 2>&1; rc=$?
check "20 sys from another view: lands in init's view, $init_view" eval 'has "mnt $init_view" && has "has /mnt/only-here no"'
check "20 sys: uid 3, gid 3, groups 3 1023 3003, each of the three" has "ids 3 3 3 / 3 3 3 / 3 1023 3003"
check "20 sys: in its home, umask 0022" eval 'has "cwd $R/home/sys" && has "umask 0022"'
check "20 sys: its home made 0700, its own" test "$(stat -c %u:%g:%a "$R/home/sys")" = 3:3:700
check "20 sys: run/user/3 made 0700, its own" test "$(stat -c %u:%g:%a "$R/run/user/3")" = 3:3:700
check "20 sys: etc/skel copied into the new home, its own" test "$(stat -c %u:%s "$R/home/sys/.profile" 2>/dev/null)" = 3:12
names=$(sed -n 's/^env \([^=]*\)=.*/\1/p' "$S/o" | sort | tr '\n' ' ')
check "20 sys: the environment whole, TERM the caller's, FOO never: $names" test "$names" = "HOME LANG LOGNAME PATH SHELL TERM TMPDIR USER XDG_RUNTIME_DIR "
check "20 sys: XDG_RUNTIME_DIR and HOME its own" eval 'has "env XDG_RUNTIME_DIR=$R/run/user/3" && has "env HOME=$R/home/sys"'
rm -f "$R/home/sys/.profile"
"$R/usr/bin/enter" --shell "$R/usr/bin/ids-sh" sys -c x > "$S/o" 2>&1; rc=$?
check "21 sys again, from init's view itself: the home kept, no skel copied" eval 'has "ids 3 3 3" && [ ! -e "$R/home/sys/.profile" ]'
inview "$R/usr/bin/enter" --shell "$R/usr/bin/ids-sh" 10123 -c x > "$S/o" 2>&1; rc=$?
check "22 an app by number, 10123: its own group and inet, 3003" has "ids 10123 10123 10123 / 10123 10123 10123 / 3003 10123"
check "22 the app: bionic's name, u0_a123, its home 0700" eval 'has "cwd $R/home/u0_a123" && [ "$(stat -c %u:%a "$R/home/u0_a123")" = 10123:700 ]'
inview "$R/usr/bin/enter" --shell "$R/usr/bin/ids-sh" root -c x > "$S/o" 2>&1; rc=$?
check "23 root: no drop, in init's view, home root" eval 'has "ids 0 0 0 / 0 0 0" && has "mnt $init_view" && has "cwd $R/root"'
setpriv --reuid 2000 --regid 2000 --groups 3003 "$R/usr/bin/enter" --shell "$R/usr/bin/ids-sh" sys -c x > "$S/o" 2>&1; rc=$?
check "24 uid 2000 runs the door: refused, nothing done" eval 'has "it is run by root" && hasnt "ids " && [ $rc = 1 ]'
(cd "$S/w/kept" && inview "$R/usr/bin/enter" --shell "$R/usr/bin/ids-sh" --dir "$S/w/kept" sys -c x) > "$S/o" 2>&1; rc=$?
check "25 --dir, the same folder in init's view: the session starts there" has "cwd $S/w/kept"
(inview sh -c 'cd /mnt && exec "$@"' sh "$R/usr/bin/enter" --shell "$R/usr/bin/ids-sh" --dir /mnt sys -c x) > "$S/o" 2>&1; rc=$?
check "26 --dir, a folder of the other view alone: another folder, the home" eval 'has "is another folder in this session" && has "cwd $R/home/sys"'
"$R/usr/bin/enter" --guide --shell "$R/usr/bin/ids-sh" guest -c x > "$S/o" 2>&1; rc=$?
check "27 --guide: the lines shown, nothing made" eval 'has "setpriv --reuid=4 --regid=4 --groups=4 --" && has "guide: nothing was run" && [ ! -e "$R/home/guest" ] && hasnt "ids "'

# 28. the names: the links a package makes are the program's own list, each
# starts its command, and any other name is refused with the list
l=$S/out/x86_64-linux-android/bionicbox.links
"$R/usr/bin/bionicbox" --list > "$S/o" 2>&1; rc=$?
check "28 --list is build.sh's bionicbox.links, $(wc -l < "$l") names" eval '[ $rc = 0 ] && [ -s "$l" ] && cmp -s "$S/o" "$l"'
mkdir -p "$S/w/links"
while read -r n; do ln -sfn "$R/usr/bin/bionicbox" "$S/w/links/$n"; done < "$l"
ln -sfn "$R/usr/bin/bionicbox" "$S/w/links/nosuch"
"$S/w/links/nosuch" > "$S/o" 2>&1; rc=$?
check "28 a name it has no command for: 2, its commands named" eval '[ $rc = 2 ] && has "its commands: $(tr "\n" " " < "$l" | sed "s/ $//")"'
"$S/w/links/enter" -h > "$S/o" 2>&1; rc=$?
check "28 a link starts its command: enter -h" eval '[ $rc = 0 ] && has "$R/usr/bin/enter: the door"'
last=$(tail -n 1 "$l")
"$S/w/links/$last" -h > "$S/o" 2>&1; rc=$?
check "28 the last, $last -h, names itself as it was started" eval '[ $rc = 0 ] && has "usage: $R/usr/bin/$last stop"'
