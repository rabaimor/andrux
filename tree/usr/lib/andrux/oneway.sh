# oneway.sh: read by the door, usr/sbin/enter, in the new view that busybox's
# unshare -m --propagation slave made, before anything is mounted there, with
# BB, the base's busybox, set by the door. It ends without leaving its shell;
# when it refuses, that shell ends, and the door mounts nothing and enters
# nothing.
# Why: a mount of a view split off from init's, as from an adb shell with su,
# is shared with every view on the phone, 81 of 188 on a Samsung phone: a
# mount made there would show in all of them. unshare's --propagation slave
# sets every mount of the new view to receive only as it makes it, measured
# on the a53 with busybox 1.38.0 on 2026-12-14: 60 shared before, none after,
# 60 slaves. Its own default, private, would cut the view off from what
# Android mounts later, and its "unchanged" fails in 1.38.0.
# What: this checks that no mount is still shared, and where one is, sets
# every mount of this view to receive only, as unshare's slave does: what the
# other views mount and unmount still arrives here, and nothing made here
# leaves. It is the call zygote makes for the view every app's view is split
# off from (Zygote.cpp, UnmountStorageOnInit).
# Its guard: it changes nothing unless this view is a new one, neither init's
# nor that of the shell that started this one. Made in init's own view, the
# same call would cut every app's view off from what Android mounts later.
# The words: busybox's mount --make-rslave, MS_SLAVE|MS_REC on /; its -o
# rslave with a made-up device fails, measured the same day.
cut_n=0
while IFS= read -r cut_l; do
	case $cut_l in *" shared:"*) cut_n=$((cut_n + 1)) ;; esac
done < /proc/self/mountinfo
if [ "$cut_n" = 0 ]; then
	echo "    no mount of this view is shared with other views: nothing to cut loose"
else
	cut_me=$("$BB" readlink /proc/self/ns/mnt 2>/dev/null)
	cut_init=$("$BB" readlink /proc/1/ns/mnt 2>/dev/null)
	cut_from=$("$BB" readlink "/proc/$PPID/ns/mnt" 2>/dev/null)
	cut_ok=1
	for cut_l in "$cut_me" "$cut_init" "$cut_from"; do
		case $cut_l in "mnt:["*"]") ;; *) cut_ok=0 ;; esac
		cut_d=${cut_l#"mnt:["}
		cut_d=${cut_d%"]"}
		case $cut_d in '' | *[!0-9]*) cut_ok=0 ;; esac
	done
	if [ "$cut_ok" != 1 ]; then
		echo "    $cut_n mounts of this view are shared with other views, and this view can't be told from init's or from its caller's: nothing changed, nothing mounted"
		exit 1
	fi
	if [ "$cut_me" = "$cut_init" ]; then
		echo "    $cut_n mounts here are shared with other views, and this shell stands in init's own view, $cut_me, not in a new one: nothing changed, nothing mounted"
		exit 1
	fi
	if [ "$cut_me" = "$cut_from" ]; then
		echo "    $cut_n mounts here are shared with other views, and this shell stands in the view of the shell that started it, $cut_me, not in a new one: nothing changed, nothing mounted"
		exit 1
	fi
	echo "    this view, $cut_me, is a new one, neither init's, $cut_init, nor its caller's, $cut_from, and $cut_n of its mounts are shared with other views: set to receive only, before anything is mounted"
	"$BB" mount --make-rslave / || {
		echo "    the mounts of this view could not be set to receive only: nothing mounted"
		exit 1
	}
	cut_n=0
	while IFS= read -r cut_l; do
		case $cut_l in *" shared:"*) cut_n=$((cut_n + 1)) ;; esac
	done < /proc/self/mountinfo
	if [ "$cut_n" != 0 ]; then
		echo "    $cut_n mounts of this view are still shared with other views after it: nothing mounted"
		exit 1
	fi
	echo "    done: no mount of this view is shared with another any more"
fi
unset cut_n cut_l cut_d cut_ok cut_me cut_init cut_from
