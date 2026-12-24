# enter-rig-env.sh: enter-rig.sh's cases of the environment a session is
# given: 30, 39, 42 and 78; sourced by it last.

# 30. Android's own variables by name alone: a name the source lacks is left out;
# conf/android adds names, never a loader's nor one the shell keeps for itself.
if run_case 30; then
	/usr/bin/rm "$RIG/system/etc/init/hw/init.rc"
	printf '%s\n' 'on early-init' '    export ANDROID_DATA /data' > "$RIG/init.environ.rc"
	door init 0 -c 'echo "${ANDROID_ROOT-none}|${BOOTCLASSPATH-none}|$ANDROID_DATA"'
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "names the source lacks left out, nothing in their place" [ "$(/usr/bin/cat "$RIG/out")" = "none|none|/data" ]
	want "and nothing said of it" [ ! -s "$RIG/err" ]
	printf '%s\n' 'on early-init' '    export ANDROID_ROOT /system' '    export VENDOR_ONLY 1' '    export LD_PRELOAD /evil.so' '    export HISTSIZE 5' \
		'    export MY_OWN_NAME android' '    export ANDROID_SOCKET_zygote 12' > "$RIG/init.environ.rc"
	printf '%s\n' "# a maker's own" 'android VENDOR_ONLY LD_PRELOAD' 'android HISTSIZE MY_OWN_NAME ANDROID_SOCKET_zygote' >> "$R/etc/enter.conf"
	door init 0 -c 'echo "${VENDOR_ONLY-none}|${ANDROID_ROOT-none}"'
	want "a name of conf/android handed, beside AOSP's" [ "$(/usr/bin/cat "$RIG/out")" = "1|/system" ]
	want "never a loader's" hasnt "$RIG/final.env" "evil.so"
	want "nor one the shell keeps for itself" hasnt "$RIG/final.env" "HISTSIZE=5"
	want "nor a service's socket" hasnt "$RIG/final.env" "ANDROID_SOCKET"
	# the caller carries MY_OWN_NAME=1 and conf/pass names it: Android's value stays
	want "a name Android hands keeps Android's value over the caller's" has "$RIG/final.env" "MY_OWN_NAME=android"
fi

# 39. Android's own variables from the export lines of init's own files, the
# same whether Android runs or not: the first line of a name, one under a
# property only while the phone has it so, the class paths from the file that
# load_exports names, none whose value init would build of a property, and
# nothing of a process. With no such line, PATH alone, and that is said.
if run_case 39; then
	env39() { door init 0 -c 'echo "${ANDROID_ROOT-none}|${BOOTCLASSPATH-none}|${ANDROID_ASSETS-none}|${EXTERNAL_STORAGE-none}|${ANDROID_DATA-none}"'; }
	# an app's process under zygote's name, its variables its own
	/usr/bin/mkdir -p "$RIG/proc/700"
	printf 'zygote64\0' > "$RIG/proc/700/cmdline"
	printf 'PATH=/evil/bin\0ANDROID_ROOT=/evil\0ANDROID_ASSETS=/evil\0' > "$RIG/proc/700/environ"
	env39
	want "init's files alone: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = "/system|/apex/a.jar:/apex/b.jar|none|none|none" ]
	want "init's own PATH" has "$RIG/final.env" ":/product/bin:/system/bin"
	want "nothing of a process" hasnt "$RIG/final.env" "/evil"
	want "silent" [ ! -s "$RIG/err" ]
	/usr/bin/mkdir -p "$RIG/vendor/etc/init/hw"
	printf '%s\n' 'on init' '    export ANDROID_ROOT /second' '    export ANDROID_DATA ${ro.data}/x' 'on init && property:ro.board=other' '    export ANDROID_ASSETS /other' \
		'on init && property:ro.board=this && property:ro.card=*' '    export EXTERNAL_STORAGE "/card"' > "$RIG/vendor/etc/init/hw/init.maker.rc"
	printf '%s\n' 'ro.board=this' 'ro.card=1' > "$RIG/props"
	env39
	want "a maker's file after init's own, by the phone's properties: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = "/system|/apex/a.jar:/apex/b.jar|none|/card|none" ]
	printf '%s\n' 'ro.board=this' > "$RIG/props"
	env39
	want "a property the phone has not: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = "/system|/apex/a.jar:/apex/b.jar|none|none|none" ]
	# Android 7 and 8: init's own environment names no PATH, and the first
	# process init started that has one says it: by its start, not its number;
	# never a later one's, nor another's child's, whatever its name holds
	/usr/bin/cp "$RIG/proc/1/environ" "$RIG/environ.9"
	printf 'HOME=/\0TERM=linux\0' > "$RIG/proc/1/environ"
	kid() { # PID NAME PARENT START [PATH]
		/usr/bin/mkdir -p "$RIG/proc/$1"
		echo "$1 ($2) S $3 1 1 0 -1 0 0 0 0 0 1 1 0 0 20 0 1 0 $4 1 1" > "$RIG/proc/$1/stat"
		printf 'A=1\0%s\0' "${5:+PATH=$5}" > "$RIG/proc/$1/environ"
	}
	kid 931 ueventd 1 40 /sbin:/system/bin
	kid 400 'late) S 1 (' 1 5000 /evil/late
	kid 410 healthd 1 20
	kid 420 'x) S 1 1 1 0 -1 0 0 0 0 0 1 1 0 0 20 0 1 0 3 (y' 931 10 /evil/child
	env39
	want "Android 7 and 8: the PATH of init's first child that has one" has "$RIG/final.env" ":/sbin:/system/bin"
	want "nobody else's" hasnt "$RIG/final.env" "/evil"
	want "and nothing said" [ ! -s "$RIG/err" ]
	/usr/bin/mv "$RIG/environ.9" "$RIG/proc/1/environ"
	/usr/bin/rm "$RIG/init.environ.rc" "$RIG/system/etc/init/hw/init.rc" "$RIG/vendor/etc/init/hw/init.maker.rc"
	env39
	want "no file: exit 0, got $rc" [ "$rc" = 0 ]
	want "none of them: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = "none|none|none|none|none" ]
	want "init's PATH still" has "$RIG/final.env" ":/product/bin:/system/bin"
	want "said" has "$RIG/err" "no export line of init's own files could be read"
	want "and nothing of PATH" hasnt "$RIG/err" "PATH could not be read"
fi

# 42. TMPDIR: the tree's own tmp, whatever etc/environment says; none when the
# tree has no tmp.
if run_case 42; then
	printf '%s\n' "TMPDIR=$RIG/t" >> "$R/etc/environment"
	door init 0 -c 'echo "$TMPDIR"'
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "the tree's tmp" [ "$(/usr/bin/cat "$RIG/out")" = "$R/tmp" ]
	/usr/bin/rmdir "$R/tmp"
	door init 0 -c 'echo "${TMPDIR-unset}"'
	want "no tmp, no TMPDIR" [ "$(/usr/bin/cat "$RIG/out")" = unset ]
fi

# 78. A broken pipe ends a program of the session, as on Linux: the signal is
# at its default there, though Rust's own start ignores it in enter itself.
if run_case 78; then
	door init 0 -c '/usr/bin/sed -n "s/^SigIgn:[^0-9a-f]*//p" /proc/self/status'
	want "exit 0, got $rc" [ "$rc" = 0 ]
	ign=$(/usr/bin/cat "$RIG/out")
	want "SIGPIPE at its default, ignored: $ign" [ -n "$ign" -a $((0x${ign:-1000} & 0x1000)) = 0 ]
fi
