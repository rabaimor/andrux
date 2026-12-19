# enter-rig-env.sh: enter-rig.sh's cases of the environment a session is
# given: 30, 39 and 42; sourced by it last.

# 30. Android's own variables by name alone: a name the source lacks is left out;
# conf/android adds names, never a loader's nor one the shell keeps for itself.
if run_case 30; then
	printf 'PATH=/system/bin\0' > "$RIG/proc/700/environ"
	printf 'PATH=/system/bin\0' > "$RIG/proc/1/environ"
	door init 0 -c 'echo "${ANDROID_ROOT-none}|${BOOTCLASSPATH-none}"'
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "names the source lacks left out, nothing in their place" [ "$(/usr/bin/cat "$RIG/out")" = "none|none" ]
	want "and nothing said of it" [ ! -s "$RIG/err" ]
	printf 'PATH=/system/bin\0ANDROID_ROOT=/system\0VENDOR_ONLY=1\0LD_PRELOAD=/evil.so\0HISTSIZE=5\0MY_OWN_NAME=android\0' > "$RIG/proc/700/environ"
	printf '%s\n' "# a maker's own" 'android VENDOR_ONLY LD_PRELOAD' 'android HISTSIZE MY_OWN_NAME' >> "$R/etc/enter.conf"
	door init 0 -c 'echo "${VENDOR_ONLY-none}|${ANDROID_ROOT-none}"'
	want "a name of conf/android handed, beside AOSP's" [ "$(/usr/bin/cat "$RIG/out")" = "1|/system" ]
	want "never a loader's" hasnt "$RIG/final.env" "evil.so"
	want "nor one the shell keeps for itself" hasnt "$RIG/final.env" "HISTSIZE=5"
	# the caller carries MY_OWN_NAME=1 and conf/pass names it: Android's value stays
	want "a name Android hands keeps Android's value over the caller's" has "$RIG/final.env" "MY_OWN_NAME=android"
fi

# 39. Android's own variables from zygote's environment: zygote64 by the first
# word of its command line, counted only as root's child of init, since any
# app can give itself the name; two of one name are no source, zygote, the
# 32-bit one, stands in when no zygote64 runs, and init's file gives PATH when
# none is; a zygote that ends while it is read gives nothing; no socket of its.
if run_case 39; then
	env39() { door init 0 -c 'echo "${ANDROID_ROOT-none}"'; }
	env39
	want "zygote64's own value, not init's: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /system ]
	want "silent" [ ! -s "$RIG/err" ]
	want "zygote64's PATH, not init's" has "$RIG/final.env" ":/product/bin:/system/bin"
	want "found by reading /proc itself, no pidof" hasnt "$RIG/log" "pidof"
	want "no socket of zygote's" hasnt "$RIG/final.env" "ANDROID_SOCKET"
	printf '%s\n' 'android ANDROID_SOCKET_zygote' >> "$R/etc/enter.conf"
	env39
	want "no socket of zygote's, though enter.conf's android names it" hasnt "$RIG/final.env" "ANDROID_SOCKET"
	/usr/bin/sed -i '/^android ANDROID_SOCKET_zygote$/d' "$R/etc/enter.conf"
	# an app's process that named itself zygote64, before the real one in the scan
	zygote 650 zygote64 '10123 10123 10123 10123' 1 'PATH=/evil/bin\0ANDROID_ROOT=/evil\0'
	# a root process that named itself so, its real number an app's
	zygote 651 zygote64 '10123 0 0 0' 1 'PATH=/evil/bin\0ANDROID_ROOT=/evil\0'
	# zygote's own child, not yet made an app: root's, its parent zygote
	zygote 652 zygote64 '0 0 0 0' 700 'PATH=/evil/bin\0ANDROID_ROOT=/evil\0'
	# a kernel thread: an empty command line
	/usr/bin/mkdir -p "$RIG/proc/653"; : > "$RIG/proc/653/cmdline"
	env39
	want "an app's, a root process's with an app's number, or zygote's child is no zygote: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /system ]
	want "nothing of theirs" hasnt "$RIG/final.env" "/evil"
	want "and nothing said" [ ! -s "$RIG/err" ]
	# two of root's, each init's child
	zygote 660 zygote64 '0 0 0 0' 1 'PATH=/two/bin\0ANDROID_ROOT=/two\0'
	env39
	want "two zygote64: exit 0, got $rc" [ "$rc" = 0 ]
	want "two zygote64: init's file alone, $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /init-root ]
	want "init's PATH" has "$RIG/final.env" ":/init/bin:/system/bin"
	want "nothing of either" hasnt "$RIG/final.env" "BOOTCLASSPATH"
	want "said" has "$RIG/err" "zygote's environment could not be read"
	/usr/bin/rm -r "$RIG/proc/660"
	# the 32-bit one beside zygote64, then alone
	zygote 710 zygote '0 0 0 0' 1 'PATH=/thirty-two/bin\0ANDROID_ROOT=/thirty-two\0'
	env39
	want "zygote64 before zygote: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /system ]
	/usr/bin/rm -r "$RIG/proc/700"
	env39
	want "zygote when no zygote64 runs: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /thirty-two ]
	want "its PATH" has "$RIG/final.env" ":/thirty-two/bin"
	want "and nothing said" [ ! -s "$RIG/err" ]
	# none: init's file, its PATH, said
	/usr/bin/rm -r "$RIG/proc/710"
	env39
	want "no zygote: exit 0, got $rc" [ "$rc" = 0 ]
	want "init's PATH, not Android's default" has "$RIG/final.env" ":/init/bin:/system/bin"
	want "said" has "$RIG/err" "zygote's environment could not be read"
	want "and nothing of PATH" hasnt "$RIG/err" "PATH could not be read"
	# a zygote64 that ends while it is read and leaves its number to an app's process
	zygote 700 zygote64 '0 0 0 0' 1 ''
	/usr/bin/rm "$RIG/proc/700/environ"; /usr/bin/mkfifo "$RIG/proc/700/environ"
	(
		/usr/bin/timeout 30 /bin/sh -c '{ printf "PATH=/gone/bin\0ANDROID_ROOT=/gone\0BOOTCLASSPATH=/gone.jar\0"; printf "Name:\tmain\nPPid:\t1\nUid:\t10123\t10123\t10123\t10123\n" > "$1/status"; } > "$1/environ"' sh "$RIG/proc/700"
	) &
	wpid=$!
	env39
	wait "$wpid"
	want "taken back: init's file alone, $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = /init-root ]
	want "nothing of it" hasnt "$RIG/final.env" "/gone"
	want "init's PATH" has "$RIG/final.env" ":/init/bin:/system/bin"
	want "said" has "$RIG/err" "zygote's environment could not be read"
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
