# kernel-rig-sud.sh: kernel-rig.sh's cases 1 to 19, sud and its stand-ins,
# sourced inside its sandbox; its helpers, check, has, target, as2000,
# startsud, are kernel-rig.sh's.

# 1. a setuid program: the caller's real numbers and groups, effective and saved 0
target 4755
as2000 env TERM=xterm "$R/usr/lib/sud/su" exit 3 > "$S/o" 2>&1; rc=$?
check "1  setuid: real 2000, effective and saved 0, groups 1015 3003" has "ids 2000 0 0 / 2000 2000 2000 / 1015 3003"
check "1  the program's exit code comes back" test $rc = 3
check "1  started in the caller's folder" has "cwd $S/w"
direct=$("$R/usr/lib/test/ids" | grep '^entry ')
check "1  its own instructions in place, its entry's bytes as a direct run's: $direct" has "$direct"

# 2. a setgid program: the file's group as effective and saved gid
target 2755 0:50
as2000 "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
check "2  setgid: uid 2000 kept, gid 2000 real, 50 effective and saved" has "ids 2000 2000 2000 / 2000 50 50 / 1015 3003"

# 3, 4. neither bit, or not root's: refused, nothing ran
target 0755
as2000 "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
check "3  no setuid or setgid bit: refused, nothing ran" eval 'has "not root'"'"'s with the setuid or setgid bit" && hasnt "ids " && [ $rc = 1 ]'
target 4755 5:5
as2000 "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
check "4  owned by uid 5: refused, nothing ran" eval 'has "not root'"'"'s with the setuid or setgid bit" && hasnt "ids " && [ $rc = 1 ]'
target 4755

# 5. the environment: built by sud, nothing of the caller's but TERM
as2000 env LD_PRELOAD=/nonexistent.so LD_LIBRARY_PATH=/x FOO=bar HOME=/x TERM=xterm-256color "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
names=$(sed -n 's/^env \([^=]*\)=.*/\1/p' "$S/o" | sort | tr '\n' ' ')
check "5  only LANG, PATH and TERM reach it, LD_PRELOAD above all: $names" test "$names" = "LANG PATH TERM "
check "5  TERM is the caller's" has "env TERM=xterm-256color"
check "5  PATH starts with the tree's" has "env PATH=$R/usr/local/bin:$R/usr/bin:"
as2000 env 'TERM=x;rm' "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
check "5  a TERM with a character a terminal name never holds is left out" hasnt "env TERM="

# 6. standard input reaches it
echo "a line" | as2000 "$R/usr/lib/sud/su" read > "$S/o" 2>&1; rc=$?
check "6  its input is the caller's" has "read a line"
mkdir -p "$S/w/in"; chmod 711 "$S/w/in"
(cd "$S/w/in" && as2000 "$R/usr/lib/sud/su") > "$S/o" 2>&1; rc=$?
check "6  a folder the caller may enter but not list: started there" has "cwd $S/w/in"

# 7. a signal from the caller's terminal goes on: SIGINT, the program's default.
# (bash starts a job behind its & with SIGINT ignored, and su keeps it so)
( env --default-signal=INT setpriv --reuid 2000 --regid 2000 --groups 3003,1015 "$R/usr/lib/sud/su" wait > "$S/o7" 2>&1; echo "rc=$?" >> "$S/o7" ) &
for _ in $(seq 50); do grep -q waiting "$S/o7" 2>/dev/null && break; sleep 0.1; done
sp=$(pgrep -f -x "$R/usr/lib/sud/su wait" | head -1)
[ -n "$sp" ] && kill -INT "$sp"
# bounded: a program that ignores the signal fails the case, never hangs the rig
for _ in $(seq 50); do grep -q '^rc=' "$S/o7" && break; sleep 0.1; done
grep -q '^rc=' "$S/o7" || { pkill -KILL -f -x "su wait"; [ -n "$sp" ] && kill -KILL "$sp"; }
wait $! 2>/dev/null
cp "$S/o7" "$S/o"; rc=$(sed -n 's/^rc=//p' "$S/o")
check "7  SIGINT to the stand-in ends the program by it: 130" test "$rc" = 130

# 8. the stand-in killed: the program gets the hangup a closed terminal gives
( setpriv --reuid 2000 --regid 2000 --groups 3003,1015 "$R/usr/lib/sud/su" wait > "$S/o8" 2>&1 ) &
for _ in $(seq 50); do grep -q waiting "$S/o8" 2>/dev/null && break; sleep 0.1; done
sp=$(pgrep -f -x "$R/usr/lib/sud/su wait" | head -1)
[ -n "$sp" ] && kill -KILL "$sp"
sleep 0.5
left=$(started wait)
check "8  the stand-in killed: its program ends too" test -z "$left"
pkill -KILL -f -x "su wait"
check "8  sud itself still listens" listening

# 9. a caller whose real and effective numbers differ: its real uid kept, as
# the kernel's setuid start keeps it; a setgid start keeps its effective uid
setpriv --ruid 2000 --euid 2001 --regid 2000 --groups 3003 "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
check "9  real 2000, effective 2001, setuid: real 2000 kept, effective and saved 0" has "ids 2000 0 0 / 2000 2000 2000 / 3003"
target 2755 0:50
setpriv --ruid 2000 --euid 2001 --regid 2000 --groups 3003 "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
check "9  the same, setgid: real 2000, effective and saved 2001, gid 2000 real, 50 effective" has "ids 2000 2001 2001 / 2000 50 50 / 3003"
target 4755
# the real uid is the kernel's to vouch for: one the caller doesn't hold never reaches sud
python3 "$S/out/sud-client.py" "$R/run/sud/socket" claim 0 > "$S/o" 2>&1; rc=$?
check "9  uid 2000 states uid 0 as its real one: the kernel refuses it, nothing ran" eval 'has "the kernel refused the request" && hasnt "ids "'
python3 "$S/out/sud-client.py" "$R/run/sud/socket" claim 2000 > "$S/o" 2>&1; rc=$?
check "9  uid 2000 states its own: started" has "ids 2000 0 0 / 2000 2000 2000 / 3003"

# 10. one process: the connector's numbers and the sender's are the same process's
python3 "$S/out/sud-client.py" "$R/run/sud/socket" reuse 2000 > "$S/o" 2>&1; rc=$?
if [ -z "$RIG_KERNEL" ]; then
	check "10 the connector's pid reused by a process of the same uid with groups 3003 1015, which sends: the groups stay the connect's, 3003" \
		eval 'has "now a process of uid 2000" && has "ids 2000 0 0 / 2000 2000 2000 / 3003" && hasnt "/ 1015 3003"'
else
	check "10 the same before Linux 4.13, where the sender's own status file says them: the sender's own groups, 3003 1015" \
		eval 'has "now a process of uid 2000" && has "ids 2000 0 0 / 2000 2000 2000 / 1015 3003"'
fi
# the status file a caller sends for its groups there, and what it may try
for f in /proc/1/status environ none; do
	python3 "$S/out/sud-client.py" "$R/run/sud/socket" status $f > "$S/o" 2>&1; rc=$?
	case $RIG_KERNEL:$f in
	:*) check "10 a kernel that keeps the groups itself, and $f sent as the status file: the groups stay 3003" eval 'has "ids 2000 0 0 / 2000 2000 2000 / 3003" && hasnt "1015"' ;;
	*:none) check "10 no status file: refused" eval 'has "no status file came with the request" && hasnt "ids "' ;;
	*) check "10 $f sent as its status file, which names groups it has not: refused" eval 'has "is not its own /proc/" && hasnt "ids "' ;;
	esac
done
python3 "$S/out/sud-client.py" "$R/run/sud/socket" gone > "$S/o" 2>&1; rc=$?
check "10 the connector ended, another process sends its request: refused" eval 'has "the process that connected" && hasnt "ids "'

python3 "$S/out/sud-client.py" "$R/run/sud/socket" parts > "$S/o" 2>&1; rc=$?
check "10 the request's second part from another process: refused" eval 'has "the request came from pid" && hasnt "ids "'

# 11. names sud never starts
for n in ../test/ids .hidden "a b"; do
	python3 "$S/out/sud-client.py" "$R/run/sud/socket" raw "$n" > "$S/o" 2>&1; rc=$?
	check "11 the name '$n': refused" eval 'has "is no plain name" && hasnt "ids "'
done
python3 "$S/out/sud-client.py" "$R/run/sud/socket" raw nosuch > "$S/o" 2>&1; rc=$?
check "11 a name with no program in the bin: refused" eval 'has "nosuch is no program sud starts" && hasnt "ids "'

# 12. each injected call failed by the kernel: the program killed, nothing of it ran
for k in 1 2 3; do
	touch "$R/run/sud/fault-$k"
	as2000 "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
	rm -f "$R/run/sud/fault-$k"
	left=$(started)
	check "12 injected call $k failed: refused, nothing ran, nothing left" eval 'has "nothing of it ran" && hasnt "ids " && [ $rc = 1 ] && [ -z "$left" ]'
done

# 13. root's stand-in starts the program itself, as a setuid file run by root
before=$(wc -l < "$S/sud.err")
env FOO=bar "$R/usr/lib/sud/su" exit 4 > "$S/o" 2>&1; rc=$?
check "13 root: the program run directly, ids 0, its exit code" eval 'has "ids 0 0 0 / 0 0 0" && [ $rc = 4 ] && [ "$(wc -l < "$S/sud.err")" = "$before" ]'
check "13 root: the caller's environment, as a setuid file run by root keeps it" has "env FOO=bar"

# a link to bionicbox in the program's own place, as packages before r25 have
# it: root's stand-in never starts itself, and sud starts no such thing
ln -sfn bionicbox "$R/usr/bin/su"
timeout -s KILL 5 "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
check "13 root, and the program itself a link to bionicbox: said, nothing started" eval 'has "is this stand-in itself" && [ $rc = 1 ]'
as2000 "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
check "13 uid 2000 the same: refused" eval 'has "not root'"'"'s with the setuid or setgid bit" && [ $rc = 1 ]'
target 4755

# 14. sud dies: the stand-in says so and ends
# (run last of the ids cases; sud is started again after it)
kill "$sudpid"; wait "$sudpid" 2>/dev/null
as2000 "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
check "14 sud not running: the stand-in says how to start it" eval 'has "sud does not answer" && [ $rc = 1 ]'
# the name taken first by uid 2000: the stand-in sends it nothing, its input above all
python3 "$S/out/sud-client.py" "$R/run/sud/socket" squat > "$S/o14" 2>&1 &
for _ in $(seq 50); do listening && break; sleep 0.1; done
echo "a password" | as2000 "$R/usr/lib/sud/su" > "$S/o" 2>&1; rc=$?
wait $!
cat "$S/o14" >> "$S/o"
check "14 the socket's name held by uid 2000: nothing sent, said" eval 'has "held by uid 2000" && has "the squatter got 0 bytes" && [ $rc = 1 ]'
startsud

# 15-19. stock busybox su and passwd, through sud
if [ -z "$RIG_BUSYBOX" ]; then
	bad "15-19 busybox su and passwd: not run, no RIG_BUSYBOX"
else
	ln -sfn busybox.suid "$R/usr/bin/su"
	ln -sfn busybox.suid "$R/usr/bin/passwd"
	echo syspw | as2000 "$R/usr/lib/sud/su" sys -c 'id; echo "home $HOME"' > "$S/o" 2>&1; rc=$?
	check "15 2000: su sys with its password lands as sys in its home" eval 'has "uid=3(sys) gid=3(sys)" && has "home $R/home/sys" && [ $rc = 0 ]'
	echo nope | as2000 "$R/usr/lib/sud/su" sys -c id > "$S/o" 2>&1; rc=$?
	check "16 2000: su sys with a wrong password: refused by su" eval 'has "incorrect password" && hasnt "uid=3" && [ $rc = 1 ]'
	old=$(grep '^sys:' "$R/etc/shadow")
	# a new password busybox's weak check takes (PASSWD_WEAK_CHECK, on as
	# Alpine's config has it): newpw1 is refused as too weak
	newpw=Ng7-qL2v-Xw9
	printf 'syspw\n%s\n%s\n' "$newpw" "$newpw" | setpriv --reuid 3 --regid 3 --groups 3003 "$R/usr/lib/sud/passwd" > "$S/o" 2>&1; rc=$?
	check "17 sys: passwd changes its own, shadow stays root's 600" eval '[ $rc = 0 ] && [ "$(grep "^sys:" "$R/etc/shadow")" != "$old" ] && [ "$(stat -c %u:%a "$R/etc/shadow")" = 0:600 ]'
	echo "$newpw" | as2000 "$R/usr/lib/sud/su" sys -c id > "$S/o" 2>&1; rc=$?
	check "17 the new password lets 2000 in as sys" has "uid=3(sys)"
	oldr=$(grep '^root:' "$R/etc/shadow")
	printf 'x\ny\ny\n' | setpriv --reuid 3 --regid 3 --groups 3003 "$R/usr/lib/sud/passwd" root > "$S/o" 2>&1; rc=$?
	check "18 sys: passwd root refused by passwd, root's line untouched" eval 'has "can'"'"'t change password for root" && [ $rc != 0 ] && [ "$(grep "^root:" "$R/etc/shadow")" = "$oldr" ]'
	echo rootpw | as2000 "$R/usr/lib/sud/su" -c id > "$S/o" 2>&1; rc=$?
	check "19 2000: su with root's password lands as root" has "uid=0(root)"
fi

