# enter-rig-storage.sh: enter-rig.sh's case of who stands in the shared
# storage or on a card as Android is stopped, 71; sourced by it after the
# others, afstand and proc from enter-rig-android.sh.

# 71. Each named by the stop with what holds it there, a folder, a root, an
# open file, a mapping, since Android's return ends it; never one that stands
# elsewhere, one of init's own, or the stop itself, typed there; and the timer
# and the feeder that a stop leaves stand in /.
if run_case 71; then
	afstand
	while read -r p f to; do proc "$p" sh /dev/null '0::/'; /usr/bin/ln -s "$to" "$RIG/proc/$p/$f"; done <<-'E'
		555 cwd /storage/emulated/0/res
		556 fd/7 /storage/emulated/0/a.txt
		558 root /mnt/media_rw/1234-5678
		559 cwd /mnt/user/0/emulated/0
		560 cwd /data/media/0/res
		561 cwd /mnt/vendor/efs
		562 cwd /storage-of-mine
	E
	proc 557 player /dev/null '0::/'
	printf '%s\n' '7000-8000 r-xp 00000000 fe:00 12   /system/bin/sh' '8000-9000 r--s 00000000 00:39 7   /storage/emulated/0/My Music/a.flac' > "$RIG/proc/557/maps"
	proc 563 sh /dev/null '0::/uid_0/pid_310'
	/usr/bin/ln -s /storage/emulated/0 "$RIG/proc/563/cwd"
	# the work and the command that waits for it, as the kernel shows them there
	standin --list 'echo sh; echo watchdog
for p in $PPID $(/usr/bin/cut -d" " -f4 "/proc/$PPID/stat"); do /usr/bin/mkdir -p "$RIG/proc/$p"; /usr/bin/ln -sfn /storage/emulated/0 "$RIG/proc/$p/cwd"; : > "$RIG/proc/$p/typed"; done'
	CWD=$RIG door init 0 stop --for 1
	want "exit 0, got $rc: $(/usr/bin/tail -3 "$RIG/out")" [ "$rc" = 0 ]
	want "said" exact "$RIG/out" "[!] ended once Android is back, for what they have open in /sdcard or on a card:"
	want "each with what holds it there, and the way that keeps it: $(/usr/bin/grep '^    ' "$RIG/out")" [ "$(/usr/bin/sed -n '/^\[!\] ended once/,/^\[+\]/p' "$RIG/out" | /usr/bin/grep '^    ')" = "    555 sh: /storage/emulated/0/res
    556 sh: /storage/emulated/0/a.txt
    557 player: /storage/emulated/0/My Music/a.flac
    558 sh: /mnt/media_rw/1234-5678
    559 sh: /mnt/user/0/emulated/0
    the files of /sdcard are in /data/media/0 too: whoever has them open there lives on" ]
	stands() { /usr/bin/readlink "/proc/$(/usr/bin/sed -n "s/^$1 //p" "$R/run/android/stopped")/cwd"; }
	want "the feeder in /, not $(stands feed)" [ "$(stands feed)" = / ]
	want "the timer in /, not $(stands timer)" [ "$(stands timer)" = / ]
	door init 0 start
	for p in "$RIG"/proc/*/typed; do /usr/bin/rm -rf "${p%/typed}"; done
	/usr/bin/rm -rf "$RIG"/proc/55[5679]
	door init 0 stop --stay
	want "one on a card alone is named" exact "$RIG/out" "    558 sh: /mnt/media_rw/1234-5678"
	want "with no way to keep it" hasnt "$RIG/out" "/data/media"
	afend
fi
