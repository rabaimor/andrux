#!/bin/sh
# pwd-rule.sh: whether the compat library, libbionic-compat, answers every
# name and number the same in its static build, the one busybox and the door
# link, as in its shared one, the one every dynamic program loads; on a phone,
# since what it hands over is bionic's own: the static build's is the NDK's
# libc.a, the shared build's the phone's own libc.so.
#
#   NDK=<ndk> LIB=<folder of pwd.c and calls.tsv> sh test/pwd-rule.sh build OUT
#       on a machine with the NDK: test/pwd-ask.c built both ways into OUT,
#       the library's etc, home and nologin a scratch folder's on the phone
#   sh test/pwd-rule.sh phone OUT SERIAL
#       on a machine with adb: OUT pushed to the phone SERIAL, run as root by
#       its su, compared, and taken away again
#
# It ends with 0 when every app's, isolated process's, other Android user's,
# maker's and the library's own file's answer agrees; 1 when one differs.
# Android's named ids, the table each libc carries, may differ by version:
# those differences are printed apart and end with 0, since the phone's own
# table is older or newer than the NDK's by design.
# Holds no path of its own but the phone's scratch folder below.
set -u
P=/data/local/tmp/pwd-rule
case ${1-} in
build)
	[ $# = 2 ] && [ -n "${NDK:-}" ] && [ -r "${LIB:-}/pwd.c" ] || { echo "usage: NDK=<ndk> LIB=<folder> $0 build OUT" >&2; exit 2; }
	T=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
	here=$(cd "$(dirname "$0")" && pwd)
	mkdir -p "$2" || exit 2
	CC="$T/aarch64-linux-android29-clang -O2 -DBIONIC_COMPAT_SYSCONFDIR=\"$P/etc\" -DBIONIC_COMPAT_HOMEDIR=\"$P/home\" -DBIONIC_COMPAT_NOLOGIN=\"$P/usr/bin/nologin\""
	for c in pwd grp lines; do $CC -c -DBIONIC_COMPAT_STATIC "$LIB/$c.c" -o "$2/$c-static.o" || exit 2; done
	"$T/llvm-ar" rcs "$2/libbionic-compat.a" "$2/pwd-static.o" "$2/grp-static.o" "$2/lines-static.o" &&
	$CC -shared -fPIC -fvisibility=hidden "$LIB/pwd.c" "$LIB/grp.c" "$LIB/lines.c" -o "$2/libbionic-compat.so" &&
	$CC -static "$here/pwd-ask.c" -Wl,$(awk -F"\\t" '/^(get|set|end)(pw|gr|login)/ && $4 == "wrap" { printf "%s--wrap=%s", s, $1; s = "," }' "$LIB/calls.tsv") "$2/libbionic-compat.a" -o "$2/ask-static" &&
	$CC "$here/pwd-ask.c" -L"$2" -lbionic-compat -Wl,-rpath,$P -o "$2/ask-dyn" || exit 2
	echo "built: $2/ask-static, $2/ask-dyn, $2/libbionic-compat.so" ;;
phone)
	[ $# = 3 ] && [ -x "$2/ask-static" ] || { echo "usage: $0 phone OUT SERIAL" >&2; exit 2; }
	S=$3
	adb -s "$S" shell "rm -rf $P; mkdir -p $P/etc" < /dev/null || exit 2
	adb -s "$S" push "$2/ask-static" "$2/ask-dyn" "$2/libbionic-compat.so" $P/ > /dev/null || exit 2
	adb -s "$S" shell su -c "'cd $P && chmod 755 ask-static ask-dyn &&
		echo ours:x:70000:70000::$P/home:/system/bin/sh > etc/passwd && echo ours:x:70000: > etc/group &&
		L=\"ours 70000 bin 2 nobody 9999 u0_a123 10123 u0_a123_cache 20123 all_a123 50123 u0_i5 90005 u10_a5 1010005 u10_a5_cache 1020005 oem_2901 2901 oem_5021 5021 mmd 1095 1096 ap_firmware 1097 8000 65534 60000 89999\" &&
		./ask-static \$L > s.txt && ./ask-dyn \$L > d.txt && echo Android \$(getprop ro.build.version.release) && paste -d\"|\" s.txt d.txt'" < /dev/null > "$2/both.txt"
	rc=$?
	adb -s "$S" shell su -c "'rm -rf $P'" < /dev/null
	[ $rc = 0 ] || { echo "the run on the phone failed, $rc" >&2; exit 2; }
	head -1 "$2/both.txt"
	bad=0
	tail -n +2 "$2/both.txt" | while IFS='|' read -r a1 a2 b1 b2; do
		[ "$a1|$a2" = "$b1|$b2" ] && continue
		key=${a1%% *}
		case $key in
		ours|70000|u[0-9]*|[1-9][0-9][0-9][0-9][0-9]*|oem_*|29[0-9][0-9]|5[0-9][0-9][0-9]|all_*)
			echo "DIFFERS, the rule: static: $a1|$a2"; echo "                   shared: $b1|$b2"; echo x >> "$2/bad" ;;
		*) echo "differs, Android's named ids: static: $a1|$a2"; echo "                              shared: $b1|$b2" ;;
		esac
	done
	if [ -s "$2/bad" ]; then rm -f "$2/bad"; echo "FAIL: the rule differs"; exit 1; fi
	echo "ok: the rule agrees" ;;
*) echo "usage: $0 build OUT | phone OUT SERIAL" >&2; exit 2 ;;
esac
