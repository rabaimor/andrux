# enter-rig-solo.sh: enter-rig.sh's cases of solo, dinit's service for the time
# Android is stopped, which af starts last and ends first: 61 to 65 and 70; sourced
# after enter-rig-android.sh, whose stand-ins it uses.
#
# dinit is a folder, dinit, a file a service, in it its sign as dinitctl list
# prints it; what is on its way gets there after the next look. solo's services
# are the links in its folder, as dinitctl enable makes them. By a file in the
# rig's folder: fails-NAME does not start, hangs-NAME stays where it is on its way up or down, needed-NAME
# is another service's too, pulls-NAME names one that ends once NAME has.
solostand() { # solostand SERVICE...: these enabled in solo
	local s
	afstand
	/usr/bin/mkdir -p "$RIG/dinit" "$R/etc/dinit.d/solo.d"
	printf '[[+]     ]' > "$RIG/dinit/boot"
	for s in "$@"; do /usr/bin/ln -s ../../../usr/lib/dinit.d/"$s" "$R/etc/dinit.d/solo.d/$s"; printf '[     {-}]' > "$RIG/dinit/$s"; done
	printf '%s\n' '#!/bin/bash' "exec $RIG/bin/dinitctl \"\$@\"" > "$R/usr/bin/dinitctl"
	/usr/bin/chmod 755 "$R/usr/bin/dinitctl"
	standin dinitctl 'echo "dinitctl $*" >> "$RIG/log"
[ -e "$RIG/dinit" ] || { echo "dinitctl: connecting to socket: No such file or directory" >&2; exit 1; }
[ ! -e "$RIG/dinit-silent" ] || exec /usr/bin/sleep 5
cd "$RIG/dinit" || exit 1
is() { [ "$(<"$1")" = "$2" ]; }
now() { printf "%s" "$2" > "$1"; }
UP="[{+}     ]" OWN="[[+]     ]" DOWN="[     {-}]" COMING="[{ }<<   ]" GOING="[   >>{ }]"
solo=$(/usr/bin/ls "$RIG/root/etc/dinit.d/solo.d")
case $1 in
list)
	for f in *; do echo "$(<"$f") $f (pid: 7)"; done
	busy=
	for f in *; do
		if [ -e "$RIG/hangs-$f" ]; then ! is "$f" "$COMING" || busy=1; continue; fi
		if is "$f" "$COMING"; then now "$f" "$UP"; busy=1; fi
		if is "$f" "$GOING"; then now "$f" "$DOWN"; [ ! -e "$RIG/pulls-$f" ] || now "$(<"$RIG/pulls-$f")" "$GOING"; fi
	done
	[ -n "$busy" ] || ! is solo "[[ ]<<   ]" 2> /dev/null || now solo "$OWN" ;;
start)
	now solo "[[ ]<<   ]"
	for f in $solo; do if [ -e "$RIG/fails-$f" ]; then now "$f" "[     {X}]"; elif is "$f" "$DOWN"; then now "$f" "$COMING"; fi; done ;;
stop)
	now solo "$DOWN"
	for f in $solo; do if [ ! -e "$RIG/needed-$f" ] && { is "$f" "$UP" || is "$f" "$COMING"; }; then now "$f" "$GOING"; fi; done ;;
release)
	n=${!#}
	if is "$n" "$OWN"; then if [ -e "$RIG/needed-$n" ]; then now "$n" "$UP"; else now "$n" "$GOING"; fi; fi
	# as dinit 0.23: the answer comes once it has stopped
	case " $* " in *" --no-wait "*) ;; *) [ ! -e "$RIG/needed-$n" ] || exec /usr/bin/sleep 5 ;; esac ;;
*) exit 1 ;;
esac
exit 0'
}
sign() { /usr/bin/cat "$RIG/dinit/$1"; }
# the first line of the log with one of the words, and the last
first() { /usr/bin/grep -E "$1" "$RIG/log" | /usr/bin/head -n 1; }
last() { /usr/bin/grep -E "$1" "$RIG/log" | /usr/bin/tail -n 1; }

# 61. Two services enabled in solo, one with a service of its own behind it:
# the stop's last step starts them, the start's first ends them all.
if run_case 61; then
	solostand networking wpa_supplicant@wlan0
	printf '[{+}     ]' > "$RIG/dinit/resolver"
	echo resolver > "$RIG/pulls-networking"
	door init 2000 stop --guide
	want "the guide names them" exact "$RIG/out" "[*] last, dinit's service solo and what is enabled in it, networking wpa_supplicant@wlan0: dinitctl start solo"
	want "and starts nothing" hasnt "$RIG/log" "dinitctl"
	door init 0 stop --stay
	want "exit 0, got $rc: $(/usr/bin/tail -3 "$RIG/out")" [ "$rc" = 0 ]
	want "both up: $(/usr/bin/tail -2 "$RIG/out")" exact "$RIG/out" "[+] started with Android stopped, by dinit's solo: networking wpa_supplicant@wlan0"
	want "asked once, after everything else of the stop" [ "$(last '^setprop |^watchdog |^ip |^dinitctl start')" = "dinitctl start --no-wait solo" ]
	: > "$RIG/log"
	door init 0 start
	want "start: exit 0, got $rc: $(/usr/bin/tail -3 "$RIG/out")" [ "$rc" = 0 ]
	want "said" exact "$RIG/out" "[+] ended before Android comes back: networking wpa_supplicant@wlan0"
	want "nothing said to go on: $(/usr/bin/grep -c 'still\|runs on' "$RIG/out")" hasnt "$RIG/out" "still"
	want "each at its end, the one behind too: $(sign networking) $(sign resolver)" [ "$(sign networking)$(sign wpa_supplicant@wlan0)$(sign resolver)$(sign solo)" = "[     {-}][     {-}][     {-}][     {-}]" ]
	want "before the watchdog's feeder and Android" [ "$(/usr/bin/grep -nE '^kill |^setprop ' "$RIG/log" | /usr/bin/head -n 1 | /usr/bin/cut -d: -f1)" -gt "$(/usr/bin/grep -n '^dinitctl ' "$RIG/log" | /usr/bin/tail -n 1 | /usr/bin/cut -d: -f1)" ]
	want "boot not touched" [ "$(sign boot)" = "[[+]     ]" ]
	afend
fi

# 62. As it ships, with nothing in it: solo on and off, so that what is enabled
# meanwhile starts at once, and not a word. The same with no dinit at all,
# where a service enabled is said.
if run_case 62; then
	solostand
	door init 0 stop --stay
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "solo on: $(sign solo)" exact "$RIG/log" "dinitctl start --no-wait solo"
	door init 0 start
	want "start: exit 0, got $rc" [ "$rc" = 0 ]
	want "solo off: $(sign solo)" [ "$(sign solo)" = "[     {-}]" ]
	want "nothing said" hasnt "$RIG/out" "solo"
	afend
fi
if run_case 62; then
	solostand
	/usr/bin/rm -rf "$RIG/dinit"
	door init 0 stop --stay
	want "no dinit: exit 0, got $rc" [ "$rc" = 0 ]
	want "nor then: $(/usr/bin/tail -1 "$RIG/out")" hasnt "$RIG/out" "dinit"
	door init 0 start
	want "and the start, got $rc" [ "$rc" = 0 ]
	want "without a word" hasnt "$RIG/out" "dinit"
	afend
fi
if run_case 62; then
	solostand networking
	/usr/bin/rm -rf "$RIG/dinit"
	door init 0 stop --stay
	want "one enabled, exit 0, got $rc" [ "$rc" = 0 ]
	want "said by the stop: $(/usr/bin/tail -1 "$RIG/out")" exact "$RIG/out" "[!] networking not started with Android stopped: dinitctl: connecting to socket: No such file or directory"
	door init 0 start
	want "and by the start, which goes on, got $rc" [ "$rc" = 0 ]
	want "with why" exact "$RIG/out" "[*] nothing of dinit's solo to end: dinitctl: connecting to socket: No such file or directory"
	afend
fi

# 63. One that fails, one another service needs too, one its owner started by
# hand, one that never ends: each said, and Android comes back.
if run_case 63; then
	solostand broken byhand hung shared
	: > "$RIG/fails-broken"
	: > "$RIG/needed-shared"
	printf '[{+}     ]' > "$RIG/dinit/shared"
	door init 0 stop --stay
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "those up" exact "$RIG/out" "[+] started with Android stopped, by dinit's solo: byhand hung shared"
	want "the one that is not" exact "$RIG/out" "[!] enabled in solo and not started: broken; dinitctl status NAME says why"
	: > "$RIG/hangs-hung"
	printf '[[+]     ]' > "$RIG/dinit/byhand"
	: > "$RIG/log"
	door init 0 start
	want "start: exit 0, got $rc: $(/usr/bin/tail -3 "$RIG/out")" [ "$rc" = 0 ]
	want "the one by hand ended with solo" exact "$RIG/out" "[+] ended before Android comes back: byhand"
	want "the shared one runs on" [ "$(sign shared)" = "[{+}     ]" ]
	want "said" exact "$RIG/out" "[*] in solo, and another service of dinit's needs it too, so it runs on: shared"
	want "the hung one said" exact "$RIG/out" "[!] still ending after 20 s, and Android comes back beside it: hung"
	want "every service of Android's back: $(asked start)" [ "$(asked start)" = "hwservicemanager vendor.wifi_hal vendor.ThermalGuard sec-thermal-1-0 logd lmkd horae netd surfaceflinger audioserver zygote_secondary zygote " ]
	afend
fi

# 64. A dinit that never answers holds neither up.
if run_case 64; then
	solostand networking
	: > "$RIG/dinit-silent"
	door init 0 stop --stay
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "said by the stop: $(/usr/bin/tail -1 "$RIG/out")" exact "$RIG/out" "[!] networking not started with Android stopped: dinitctl start: no answer"
	door init 0 start
	want "start: exit 0, got $rc" [ "$rc" = 0 ]
	want "said by the start" exact "$RIG/out" "[*] nothing of dinit's solo to end: dinitctl list: no answer"
	want "Android back" has "$RIG/log" "setprop ctl.start zygote"
	afend
fi

# 65. A start that gives up, its watchdog's feeder still there: Android stays
# stopped, so solo is on again.
if run_case 65; then
	solostand networking
	door init 0 stop --stay
	standin kill 'exit 0'
	door init 0 start
	want "exit 1, got $rc" [ "$rc" = 1 ]
	want "nothing of Android's started" [ -z "$(asked start)" ]
	want "the service up again: $(sign networking)" [ "$(sign networking)" = "[{+}     ]" ]
	want "said" [ "$(/usr/bin/tail -n 1 "$RIG/out")" = "[+] started with Android stopped, by dinit's solo: networking" ]
	afend
fi

# 70. One that is not up by the end of the wait, beside one that is: the stop
# ends all the same and names each for what it is; the start ends both.
if run_case 70; then
	solostand networking slow
	: > "$RIG/hangs-slow"
	door init 0 stop --stay
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "what is up, alone: $(/usr/bin/tail -2 "$RIG/out")" exact "$RIG/out" "[+] started with Android stopped, by dinit's solo: networking"
	want "what still starts" exact "$RIG/out" "[*] still starting after 20 s: slow"
	want "which is no failure" hasnt "$RIG/out" "not started"
	/usr/bin/rm "$RIG/hangs-slow"
	door init 0 start
	want "start: exit 0, got $rc" [ "$rc" = 0 ]
	want "both gone: $(/usr/bin/grep ended "$RIG/out")" exact "$RIG/out" "[+] ended before Android comes back: networking slow"
	afend
fi
