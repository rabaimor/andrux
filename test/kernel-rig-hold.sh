# kernel-rig-hold.sh: kernel-rig.sh's cases 51 to 56, sourced inside its
# sandbox after kernel-rig-tty.sh, whose folders and helpers they use: a start
# held at each of its steps while a key, a hangup or a kill comes; sud ended
# and started again under a session; and stock busybox's su and login.
#
# Until its three injected calls have run, the program is full root. The steps
# are cmd/sud/start.rs's: fork, the child's first line; trace, before it asks to
# be traced; stop, before its exec; exec, after it; 1 2 3, before each call; go,
# the ids done, before it is let go.
steps="fork trace stop exec 1 2 3 go"

# held ACT LAST EXPECTED...: at each step but go the facts EXPECTED, at go LAST,
# since by then the program is in front and a key is its own; at each nothing
# left and nothing run as real root. The steps where one is missing are said.
held() {
	local act=$1 last=$2 s f wrong= all=
	shift 2
	for s in $steps; do
		rm -f "$T/mark" "$R/run/sud/held-$s"
		touch "$R/run/sud/hold-$s"
		HOLD="$R/run/sud/hold-$s" ACT=$act SUD=$sudpid timeout -s KILL 30 python3 "$S/out/tty-cases.py" held "$T" "$R/usr/lib/sud/su" > "$S/h" 2>&1
		rm -f "$R/run/sud/hold-$s"
		pkill -KILL -x sud-tty; pkill -KILL -x su
		all="$all$s: $(tr '\n' ';' < "$S/h")
"
		for f in "real root 0" "left 0" "rest 0"; do grep -qxF -- "$f" "$S/h" || wrong="$wrong $s"; done
		if [ "$s" = go ]; then
			grep -qxF -- "$last" "$S/h" || wrong="$wrong $s"
		else
			for f in "$@"; do grep -qxF -- "$f" "$S/h" || wrong="$wrong $s"; done
		fi
		grep -q 'mark ids 0\|mark .*|ids 0\|missing' "$S/h" && wrong="$wrong $s"
	done
	printf '%s' "$all" > "$S/o"; rc=$wrong
	[ -z "$wrong" ]
}
check "51 Ctrl+C at each step of a start: it goes on, its ids the caller's; the last ends the program" \
	held c "job signal 2" "mark ids 2000 0 0" "job running"
check "51 Ctrl+\\ at each step: the same" held quit "job signal 3" "mark ids 2000 0 0" "job running"
check "51 Ctrl+Z at each step: the same, the last stops it" held z "job stopped 20" "mark ids 2000 0 0" "job running"
check "52 the terminal closed at each step: nothing left, nothing ran as real root" held close "left 0"
check "52 su killed at each step: the same" held su "job signal 9" "job signal 9"
check "53 sud's own process killed at each step: nothing of the program ran" held kill "mark none" "mark none"

# 54. sud ended under a session as dinit ends it for an upgrade, by a signal to
# its whole group; its log is a pipe, whose reader goes with it. The session
# goes on
kill "$sudpid"; wait "$sudpid" 2>/dev/null
setsid sh -c 'env -i --default-signal PATH=/usr/bin "$0" 2>&1 | cat >> "$1"' "$R/usr/bin/sud" "$S/sud.err" & sudgroup=$!
for _ in $(seq 50); do listening && break; sleep 0.1; done
rm -f "$T/now" "$T/done"
timeout -s KILL 30 python3 "$S/out/tty-cases.py" restart "$T" "$R/usr/lib/sud/su" > "$S/o" 2>&1 & rcase=$!
for _ in $(seq 100); do [ -e "$T/now" ] && break; sleep 0.05; done
inside=$(pgrep -g "$sudgroup" | wc -l)
kill -- "-$sudgroup"; wait "$sudgroup" 2>/dev/null; sleep 0.1
left=$(pgrep -g "$sudgroup" | wc -l)
startsud
: > "$T/done"
wait $rcase; rc="$inside in sud's group before, $left after"
check "54 sud's group, its log's reader in it, ended whole" test "$inside $left" = "3 0"
check "54 sud ended and started again under a session: it goes on to its end" eval 'has "job exit 5" && has "screen ready|one|line one|ready|two|line two|"'
as2000 "$R/usr/lib/sud/su" exit 3 > "$S/o" 2>&1; rc=$?
check "54 and the new sud starts the next" test $rc = 3

# 55. stock busybox, on a terminal: the model is the same busybox as a setuid
# file the kernel starts
if [ -z "$RIG_BUSYBOX" ]; then
	bad "55 busybox su and login on a terminal: not run, no RIG_BUSYBOX"
else
	printf 'root:%s:20000:0:99999:7:::\nsys:%s:20000:0:99999:7:::\n' "$h0" "$h3" > "$R/etc/shadow"
	for n in su login; do
		cp "$RIG_BUSYBOX" "$S/suid/$n"; chmod 4755 "$S/suid/$n"
		ln -sfn busybox.suid "$R/usr/bin/$n"
		ln -sfn ../../bin/bionicbox "$R/usr/lib/sud/$n"
	done
	tty_case stock "$S/suid/su" m; tty_case stock "$R/usr/lib/sud/su" o; rc=0
	diff "$S/m" "$S/o" >> "$S/o"
	check "55 busybox su: job control in its shell, a job stopped and brought back" eval 'hasnt "---" && has "job exit 3" && hasnt "job control turned off" && hasnt missing'
	tty_case stocklogin "$S/suid/login" m; tty_case stocklogin "$R/usr/lib/sud/login" o; rc=0
	diff "$S/m" "$S/o" >> "$S/o"
	check "55 busybox login: the same" eval 'hasnt "---" && has "job exit 3" && hasnt "job control turned off" && hasnt missing'
	tty_case inner "$S/suid/su" m; tty_case inner "$R/usr/lib/sud/su" o; rc=0
	diff "$S/m" "$S/o" >> "$S/o"
	check "55 su stopped with a job of its shell in front, then fg: su's own group is in front, as the kernel has it" \
		eval 'hasnt "---" && has "job stopped 19" && has "the job goes on" && hasnt missing'
	python3 "$S/out/sud-client.py" "$R/run/sud/socket" raw busybox > "$S/o" 2>&1; rc=0
	check "56 busybox under its own name, which would run any command: refused" has "busybox is no program sud starts"
fi
