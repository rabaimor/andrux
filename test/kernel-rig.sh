#!/bin/bash
# kernel-rig.sh: what the kernel does for bionicbox, run for real on a Linux
# machine, never a phone: the door's way into init's view, its drop with the
# whole group list and its read-back, the home it makes; and sud, its start
# by ptrace and its stand-ins. The sandbox is a phone in miniature in a user
# namespace of its own, with a pid namespace whose process 1 stands for init
# a mount namespace whose tmpfs, nosuid as Android's /data, is the root, and
# a network namespace, where sud's abstract socket lives apart from the Dell's.
# Inner numbers up to 65535 are real users there (/etc/subuid's block), so
# uid 2000 with groups 3003 and 1015 is a caller as on a phone.
#
# The program under test is a release in all but one thing, the Cargo feature
# kfault: run/sud/fault-<k> makes sud's k-th injected call one no kernel has,
# so the kernel itself fails it. It is built here, by bionicbox/build.sh, for
# test/kernel-rig.layout, whose ROOT is /tmp/kernel-rig/root; RIG_BIONICBOX
# names one built so elsewhere, as enter-mutants.sh does for each mutant.
#
# Its stock programs: test/sud-ids.c, built here by the NDK's clang, a setuid
# program that prints what the kernel gave it; and a busybox with su and
# passwd built for the same layout, RIG_BUSYBOX, made by
#   LAYOUT=test/kernel-rig.layout OUT=/tmp/kernel-rig-bb bash ~/tmp/andrux-switch/bb-users/build-x86_64.sh
# Without RIG_BUSYBOX its cases fail as not run.
#
# Start it inside a scope that caps its tasks and memory:
#   RIG_BUSYBOX=/tmp/kernel-rig-bb/busybox systemd-run --user --scope -q -p TasksMax=300 -p MemoryMax=1G timeout 600 bash test/kernel-rig.sh
set -u
PATH=/usr/bin
export PATH
HERE=$(cd "$(dirname "$0")/.." && pwd -P)
S=/tmp/kernel-rig
R=$S/root
NDK=${NDK:-/w16/solo/build/ndk-r30/android-ndk-r30/toolchains/llvm/prebuilt/linux-x86_64}

if [ "${1-}" != --inside ]; then
	case $(cat /proc/self/cgroup) in
	*run-*.scope*) ;;
	*) echo "not inside a systemd scope with a task cap: start it by the line in this file's head; nothing ran"; exit 2 ;;
	esac
	if [ -e "$S/lock" ] && kill -0 "$(cat "$S/lock")" 2>/dev/null; then echo "another kernel rig runs, pid $(cat "$S/lock"): nothing ran"; exit 2; fi
	mkdir -p "$S/root" "$S/out" && echo $$ > "$S/lock" || exit 2
	if [ -n "${RIG_BIONICBOX:-}" ]; then
		# a build made elsewhere, as enter-mutants.sh hands one: kfault, this layout
		mkdir -p "$S/out/x86_64-linux-android" && cp "$RIG_BIONICBOX" "$S/out/x86_64-linux-android/bionicbox" || exit 2
	else
		echo "building bionicbox, feature kfault, for $HERE/test/kernel-rig.layout"
		LAYOUT=$HERE/test/kernel-rig.layout OUT=$S/out CARGO_TARGET_DIR=$S/target sh "$HERE/bionicbox/build.sh" --kfault x86_64-linux-android > "$S/build.log" 2>&1 \
			|| { tail -20 "$S/build.log"; echo "the build failed: nothing ran"; exit 2; }
	fi
	"$NDK/bin/clang" --target=x86_64-linux-android24 -static -O2 -o "$S/out/sud-ids" "$HERE/test/sud-ids.c" \
		|| { echo "sud-ids.c did not build: nothing ran"; exit 2; }
	bb=${RIG_BUSYBOX:-}
	if [ -n "$bb" ] && ! grep -aq "$R/etc/shadow" "$bb"; then echo "RIG_BUSYBOX, $bb, names no $R/etc/shadow: built for another root; nothing ran"; exit 2; fi
	cp "$HERE/test/sud-client.py" "$S/out/"
	unshare --user --map-root-user --map-auto --setgroups allow --pid --fork --mount-proc --mount --net \
		env -i PATH=/usr/bin RIG_BUSYBOX="$bb" bash "$0" --inside
	rc=$?
	rm -f "$S/lock"
	exit $rc
fi

# ---------------------------------------------------------------- inside
pass=0
fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; [ -n "${2-}" ] && printf '%s\n' "$2" | sed 's/^/     /'; }
check() { # check NAME COND-TEXT, by the exit of the command after
	local n=$1; shift
	if "$@"; then ok "$n"; else bad "$n" "$(cat "$S/o" 2>/dev/null; echo "rc=$rc")"; fi
}
has() { grep -qF -- "$1" "$S/o"; }
hasnt() { ! grep -qF -- "$1" "$S/o"; }

mount -t tmpfs -o mode=755,nosuid,nodev tmpfs "$R" || { echo "no tmpfs on $R"; exit 2; }
mkdir -p "$R/usr/bin" "$R/usr/lib/sud" "$R/usr/lib/test" "$R/run" "$R/etc" "$R/tmp" "$R/root" "$R/home" "$S/w"
chmod 1777 "$R/tmp"; chmod 755 "$S/w"
cp "$S/out/x86_64-linux-android/bionicbox" "$R/usr/bin/bionicbox"
for n in sud su passwd; do ln -s bionicbox "$R/usr/bin/$n"; done
cp "$S/out/sud-ids" "$R/usr/lib/test/ids"
# the users: sys taken, in inet and media_rw, its home made by the door's
# first entry; guest a line alone; an app has no line
printf 'root:x:0:0:root:%s/root:%s/usr/bin/sh\nsys:x:3:3::%s/home/sys:%s/usr/bin/sh\nguest:x:4:4::%s/home/guest:%s/usr/bin/sh\n' "$R" "$R" "$R" "$R" "$R" "$R" > "$R/etc/passwd"
printf 'root:x:0:\nsys:x:3:\nmedia_rw:x:1023:sys\ninet:x:3003:sys\n' > "$R/etc/group"
# the door: its link, the base's table for a home's mode, a skel, and a
# plain copy of sud-ids as the shell it starts
mkdir -p "$R/usr/lib/base" "$R/etc/skel/.config"
cp "$HERE/tree/usr/lib/base/layout" "$R/usr/lib/base/layout"
ln -s bionicbox "$R/usr/bin/enter"
cp "$S/out/sud-ids" "$R/usr/bin/ids-sh"
echo 'a skel file' > "$R/etc/skel/.profile"
if [ -n "$RIG_BUSYBOX" ]; then
	cp "$RIG_BUSYBOX" "$R/usr/bin/busybox"
	chmod 4755 "$R/usr/bin/busybox"
	for n in sh id; do ln -s busybox "$R/usr/bin/$n"; done
	h0=$("$R/usr/bin/busybox" cryptpw rootpw) h3=$("$R/usr/bin/busybox" cryptpw syspw)
	printf 'root:%s:20000:0:99999:7:::\nsys:%s:20000:0:99999:7:::\n' "$h0" "$h3" > "$R/etc/shadow"
	chmod 600 "$R/etc/shadow"
fi
# the program sud starts as su, for the cases that name it
target() { # target MODE [OWNER:GROUP] [FILE]
	local f=${3:-$R/usr/lib/test/ids}
	chown "${2:-0:0}" "$f" && chmod "$1" "$f" && ln -sfn "$(realpath --relative-to="$R/usr/lib/sud" "$f")" "$R/usr/lib/sud/su"
}
# every call bounded: a start that hangs fails its case, never the rig
as2000() { timeout -s KILL 20 setpriv --reuid 2000 --regid 2000 --groups 3003,1015 "$@"; }
# the program sud started, by its command line: its name is su, as the
# stand-in's, but its first word is su, the stand-in's its full path
started() { pgrep -f -x "su${1:+ $1}"; }
sudlog() { cat "$S/sud.err"; }

# sud's abstract socket, by its name in the kernel's list
listening() { grep -q " @$R/run/sud/socket\$" /proc/net/unix; }
# sud started as dinit would, with a variable of its own that no program may see
startsud() {
	env -i PATH=/usr/bin SUD_OWN=dinit "$R/usr/bin/sud" 2>> "$S/sud.err" &
	sudpid=$!
	for _ in $(seq 50); do listening && break; sleep 0.1; done
}
: > "$S/sud.err"
mkdir -p "$R/run/sud"
startsud
listening || { bad "sud listens" "$(sudlog)"; exit 1; }
ok "sud listens on @$R/run/sud/socket"
cd "$S/w" || exit 2

# 1. a setuid program: the caller's real numbers and groups, effective and saved 0
target 4755
as2000 env TERM=xterm "$R/usr/bin/su" exit 3 > "$S/o" 2>&1; rc=$?
check "1  setuid: real 2000, effective and saved 0, groups 1015 3003" has "ids 2000 0 0 / 2000 2000 2000 / 1015 3003"
check "1  the program's exit code comes back" test $rc = 3
check "1  started in the caller's folder" has "cwd $S/w"
direct=$("$R/usr/lib/test/ids" | grep '^entry ')
check "1  its own instructions in place, its entry's bytes as a direct run's: $direct" has "$direct"

# 2. a setgid program: the file's group as effective and saved gid
target 2755 0:50
as2000 "$R/usr/bin/su" > "$S/o" 2>&1; rc=$?
check "2  setgid: uid 2000 kept, gid 2000 real, 50 effective and saved" has "ids 2000 2000 2000 / 2000 50 50 / 1015 3003"

# 3, 4. neither bit, or not root's: refused, nothing ran
target 0755
as2000 "$R/usr/bin/su" > "$S/o" 2>&1; rc=$?
check "3  no setuid or setgid bit: refused, nothing ran" eval 'has "not root'"'"'s with the setuid or setgid bit" && hasnt "ids " && [ $rc = 1 ]'
target 4755 5:5
as2000 "$R/usr/bin/su" > "$S/o" 2>&1; rc=$?
check "4  owned by uid 5: refused, nothing ran" eval 'has "not root'"'"'s with the setuid or setgid bit" && hasnt "ids " && [ $rc = 1 ]'
target 4755

# 5. the environment: built by sud, nothing of the caller's but TERM
as2000 env LD_PRELOAD=/nonexistent.so LD_LIBRARY_PATH=/x FOO=bar HOME=/x TERM=xterm-256color "$R/usr/bin/su" > "$S/o" 2>&1; rc=$?
names=$(sed -n 's/^env \([^=]*\)=.*/\1/p' "$S/o" | sort | tr '\n' ' ')
check "5  only LANG, PATH and TERM reach it, LD_PRELOAD above all: $names" test "$names" = "LANG PATH TERM "
check "5  TERM is the caller's" has "env TERM=xterm-256color"
check "5  PATH starts with the tree's" has "env PATH=$R/usr/local/bin:$R/usr/bin:"
as2000 env 'TERM=x;rm' "$R/usr/bin/su" > "$S/o" 2>&1; rc=$?
check "5  a TERM with a character a terminal name never holds is left out" hasnt "env TERM="

# 6. standard input reaches it
echo "a line" | as2000 "$R/usr/bin/su" read > "$S/o" 2>&1; rc=$?
check "6  its input is the caller's" has "read a line"
mkdir -p "$S/w/in"; chmod 711 "$S/w/in"
(cd "$S/w/in" && as2000 "$R/usr/bin/su") > "$S/o" 2>&1; rc=$?
check "6  a folder the caller may enter but not list: started there" has "cwd $S/w/in"

# 7. a signal from the caller's terminal goes on: SIGINT, the program's default
( setpriv --reuid 2000 --regid 2000 --groups 3003,1015 "$R/usr/bin/su" wait > "$S/o7" 2>&1; echo "rc=$?" >> "$S/o7" ) &
for _ in $(seq 50); do grep -q waiting "$S/o7" 2>/dev/null && break; sleep 0.1; done
sp=$(pgrep -f -x "$R/usr/bin/su wait" | head -1)
[ -n "$sp" ] && kill -INT "$sp"
# bounded: a program that ignores the signal fails the case, never hangs the rig
for _ in $(seq 50); do grep -q '^rc=' "$S/o7" && break; sleep 0.1; done
grep -q '^rc=' "$S/o7" || { pkill -KILL -f -x "su wait"; [ -n "$sp" ] && kill -KILL "$sp"; }
wait $! 2>/dev/null
cp "$S/o7" "$S/o"; rc=$(sed -n 's/^rc=//p' "$S/o")
check "7  SIGINT to the stand-in ends the program by it: 130" test "$rc" = 130

# 8. the stand-in killed: the program gets the hangup a closed terminal gives
( setpriv --reuid 2000 --regid 2000 --groups 3003,1015 "$R/usr/bin/su" wait > "$S/o8" 2>&1 ) &
for _ in $(seq 50); do grep -q waiting "$S/o8" 2>/dev/null && break; sleep 0.1; done
sp=$(pgrep -f -x "$R/usr/bin/su wait" | head -1)
[ -n "$sp" ] && kill -KILL "$sp"
sleep 0.5
left=$(started wait)
check "8  the stand-in killed: its program ends too" test -z "$left"
pkill -KILL -f -x "su wait"
check "8  sud itself still listens" listening

# 9. a caller whose real and effective numbers differ: its real uid kept, as
# the kernel's setuid start keeps it; a setgid start keeps its effective uid
setpriv --ruid 2000 --euid 2001 --regid 2000 --groups 3003 "$R/usr/bin/su" > "$S/o" 2>&1; rc=$?
check "9  real 2000, effective 2001, setuid: real 2000 kept, effective and saved 0" has "ids 2000 0 0 / 2000 2000 2000 / 3003"
target 2755 0:50
setpriv --ruid 2000 --euid 2001 --regid 2000 --groups 3003 "$R/usr/bin/su" > "$S/o" 2>&1; rc=$?
check "9  the same, setgid: real 2000, effective and saved 2001, gid 2000 real, 50 effective" has "ids 2000 2001 2001 / 2000 50 50 / 3003"
target 4755
# the real uid is the kernel's to vouch for: one the caller doesn't hold never reaches sud
python3 "$S/out/sud-client.py" "$R/run/sud/socket" claim 0 > "$S/o" 2>&1; rc=$?
check "9  uid 2000 states uid 0 as its real one: the kernel refuses it, nothing ran" eval 'has "the kernel refused the request" && hasnt "ids "'
python3 "$S/out/sud-client.py" "$R/run/sud/socket" claim 2000 > "$S/o" 2>&1; rc=$?
check "9  uid 2000 states its own: started" has "ids 2000 0 0 / 2000 2000 2000 / 3003"

# 10. one process: the connector's numbers and the sender's are the same process's
python3 "$S/out/sud-client.py" "$R/run/sud/socket" reuse 2000 > "$S/o" 2>&1; rc=$?
check "10 the connector's pid reused by a process of the same uid with groups 3003 1015, which sends: the groups stay the connect's, 3003" \
	eval 'has "now a process of uid 2000" && has "ids 2000 0 0 / 2000 2000 2000 / 3003" && hasnt "/ 1015 3003"'
python3 "$S/out/sud-client.py" "$R/run/sud/socket" gone > "$S/o" 2>&1; rc=$?
check "10 the connector ended, another process sends its request: refused" eval 'has "the process that connected" && hasnt "ids "'

# 11. names sud never starts
for n in ../test/ids .hidden "a b"; do
	python3 "$S/out/sud-client.py" "$R/run/sud/socket" raw "$n" > "$S/o" 2>&1; rc=$?
	check "11 the name '$n': refused" eval 'has "is no plain name" && hasnt "ids "'
done
python3 "$S/out/sud-client.py" "$R/run/sud/socket" raw nosuch > "$S/o" 2>&1; rc=$?
check "11 a name with no link in usr/lib/sud: refused" eval 'has "nosuch is no program sud starts" && hasnt "ids "'

# 12. each injected call failed by the kernel: the program killed, nothing of it ran
for k in 1 2 3; do
	touch "$R/run/sud/fault-$k"
	as2000 "$R/usr/bin/su" > "$S/o" 2>&1; rc=$?
	rm -f "$R/run/sud/fault-$k"
	left=$(started)
	check "12 injected call $k failed: refused, nothing ran, nothing left" eval 'has "nothing of it ran" && hasnt "ids " && [ $rc = 1 ] && [ -z "$left" ]'
done

# 13. root's stand-in starts the program itself, as a setuid file run by root
before=$(wc -l < "$S/sud.err")
env FOO=bar "$R/usr/bin/su" exit 4 > "$S/o" 2>&1; rc=$?
check "13 root: the program run directly, ids 0, its exit code" eval 'has "ids 0 0 0 / 0 0 0" && [ $rc = 4 ] && [ "$(wc -l < "$S/sud.err")" = "$before" ]'
check "13 root: the caller's environment, as a setuid file run by root keeps it" has "env FOO=bar"

# 14. sud dies: the stand-in says so and ends
# (run last of the ids cases; sud is started again after it)
kill "$sudpid"; wait "$sudpid" 2>/dev/null
as2000 "$R/usr/bin/su" > "$S/o" 2>&1; rc=$?
check "14 sud not running: the stand-in says how to start it" eval 'has "sud does not answer" && [ $rc = 1 ]'
# the name taken first by uid 2000: the stand-in sends it nothing, its input above all
python3 "$S/out/sud-client.py" "$R/run/sud/socket" squat > "$S/o14" 2>&1 &
for _ in $(seq 50); do listening && break; sleep 0.1; done
echo "a password" | as2000 "$R/usr/bin/su" > "$S/o" 2>&1; rc=$?
wait $!
cat "$S/o14" >> "$S/o"
check "14 the socket's name held by uid 2000: nothing sent, said" eval 'has "held by uid 2000" && has "the squatter got 0 bytes" && [ $rc = 1 ]'
startsud

# 15-19. stock busybox su and passwd, through sud
if [ -z "$RIG_BUSYBOX" ]; then
	bad "15-19 busybox su and passwd: not run, no RIG_BUSYBOX"
else
	ln -sfn ../../bin/busybox "$R/usr/lib/sud/su"
	ln -sfn ../../bin/busybox "$R/usr/lib/sud/passwd"
	echo syspw | as2000 "$R/usr/bin/su" sys -c 'id; echo "home $HOME"' > "$S/o" 2>&1; rc=$?
	check "15 2000: su sys with its password lands as sys in its home" eval 'has "uid=3(sys) gid=3(sys)" && has "home $R/home/sys" && [ $rc = 0 ]'
	echo nope | as2000 "$R/usr/bin/su" sys -c id > "$S/o" 2>&1; rc=$?
	check "16 2000: su sys with a wrong password: refused by su" eval 'has "incorrect password" && hasnt "uid=3" && [ $rc = 1 ]'
	old=$(grep '^sys:' "$R/etc/shadow")
	# a new password busybox's weak check takes (PASSWD_WEAK_CHECK, on as
	# Alpine's config has it): newpw1 is refused as too weak
	newpw=Ng7-qL2v-Xw9
	printf 'syspw\n%s\n%s\n' "$newpw" "$newpw" | setpriv --reuid 3 --regid 3 --groups 3003 "$R/usr/bin/passwd" > "$S/o" 2>&1; rc=$?
	check "17 sys: passwd changes its own, shadow stays root's 600" eval '[ $rc = 0 ] && [ "$(grep "^sys:" "$R/etc/shadow")" != "$old" ] && [ "$(stat -c %u:%a "$R/etc/shadow")" = 0:600 ]'
	echo "$newpw" | as2000 "$R/usr/bin/su" sys -c id > "$S/o" 2>&1; rc=$?
	check "17 the new password lets 2000 in as sys" has "uid=3(sys)"
	oldr=$(grep '^root:' "$R/etc/shadow")
	printf 'x\ny\ny\n' | setpriv --reuid 3 --regid 3 --groups 3003 "$R/usr/bin/passwd" root > "$S/o" 2>&1; rc=$?
	check "18 sys: passwd root refused by passwd, root's line untouched" eval 'has "can'"'"'t change password for root" && [ $rc != 0 ] && [ "$(grep "^root:" "$R/etc/shadow")" = "$oldr" ]'
	echo rootpw | as2000 "$R/usr/bin/su" -c id > "$S/o" 2>&1; rc=$?
	check "19 2000: su with root's password lands as root" has "uid=0(root)"
fi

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

kill "$sudpid" 2>/dev/null
echo "sud's own lines:"; sed 's/^/  /' "$S/sud.err"
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
