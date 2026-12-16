# environ.sh: the environment every entry starts from, built by root and
# handed on whole, so nothing of the caller's, of init's or of the root
# solution's reaches a session unless it is named here. Read as root by
# usr/bin/enter, in init's view before the drop, and by usr/bin/initrc
# for its root parts, with three words: R, the system's root; U, the
# entering user's number, empty for words that hold for every user, as
# sshd's lines; BB, the base's busybox, its one tool. Sourced, it adds NAME=VALUE words to the
# positional parameters of the shell that reads it, and leaves ev_names, the
# names it added beside PATH, ev_path, that PATH, ev_nopath, 1 when
# Android's own PATH could not be read, and ev_nozygote, 1 when zygote's
# environment could not be, so no name of Android's but PATH was.
#
# What it adds:
#   Android's own variables, each by its name, read from Android: the names
#     AOSP's init exports, ev_android below, and those of etc/enter.conf's
#     android lines; a name Android does not set is left out, and so is one
#     no session may take, ev_ok's, whatever list names it.
#   PATH: the tree's usr/local/bin and usr/bin, the same for every user, as
#     Alpine's etc/profile has /usr/local/bin and /usr/bin (sbin and bin are
#     links into usr/bin here); then Android's own PATH, read from Android by
#     name, or Android's default without it, which Android's own tools need.
#     etc/profile sets none, since a fixed line there would drop Android's.
#   TMPDIR: the tree's own tmp, where Linux's programs would take /tmp, which
#     Android lacks; measured on the a53 on 2026-12-14, Claude Code as bin
#     stopped at mkdir /tmp without it. A user's own profile may set another.
#   LANG: C.UTF-8, bionic's one UTF-8 locale, for every session and service,
#     the shells that read no profile among them; Alpine's
#     etc/profile.d/20locale.sh keeps it, ${LANG:-C.UTF-8}, so a profile.d
#     file or the user's own profile may set another.
#   XDG_RUNTIME_DIR: run/user/U, the user's own RAM folder, as the XDG base
#     directory specification asks; made by the door before the drop and by
#     initrc at a new boot. Left out when U is empty.
# Android's values are read from zygote's environment, /proc/<pid>/environ,
# NAME=VALUE records each ended by a zero byte: init starts with PATH and its
# boot stamps alone, and exports the rest later, so only a process it starts
# after them holds them, measured on a Samsung phone in 2026-12. zygote64 is
# found among pidof's answers by the first word of its command line, its
# status's Name being main; then zygote, the 32-bit one, when no zygote64
# runs. Either counts only as root's and init's own child, the four Uid
# numbers of its status 0 and its PPid 1, since any app can give itself the
# name. Two of one name, or none, and init's file alone is read, which
# holds PATH: ev_nozygote is then 1. A name handed already keeps its value,
# so zygote's PATH comes before init's.

ev_android='ANDROID_BOOTLOGO ANDROID_ROOT ANDROID_ASSETS ANDROID_DATA ANDROID_STORAGE ANDROID_ART_ROOT ANDROID_I18N_ROOT ANDROID_TZDATA_ROOT EXTERNAL_STORAGE ASEC_MOUNTPOINT DOWNLOAD_CACHE BOOTCLASSPATH DEX2OATBOOTCLASSPATH SYSTEMSERVERCLASSPATH STANDALONE_SYSTEMSERVER_JARS'
ev_init=/proc/1/environ
ev_default=/product/bin:/apex/com.android.runtime/bin:/apex/com.android.art/bin:/system_ext/bin:/system/bin:/system/xbin:/odm/bin:/vendor/bin:/vendor/xbin

# Whether a name may be handed to a session: a plain name; none the door sets
# itself; no loader's; no socket of zygote's, a number that means something
# inside zygote alone; none Android's sh keeps for itself, which would end
# the part that reads it.
ev_ok() {
	case $1 in ''|[0-9]*|*[!A-Za-z0-9_]*) return 1 ;; esac
	case $1 in HOME|USER|LOGNAME|SHELL|PATH|ENTER_*|LD_*|ANDROID_SOCKET_*) return 1 ;; esac
	case $1 in KSH_VERSION|HISTSIZE|HISTFILE|TMOUT|COLUMNS|LINES|OPTIND|RANDOM|SECONDS|IFS|PPID|USER_ID|KSHUID|KSHGID|KSHEGID|BASHPID|EPOCHREALTIME|PGRP|ENV) return 1 ;; esac
	return 0
}

ev_want=" $ev_android "
if [ -r "$R/etc/enter.conf" ]; then
	while read -r ev_k ev_rest || [ -n "$ev_k" ]; do
		[ "$ev_k" = android ] || continue
		for ev_n in $ev_rest; do ev_want="$ev_want$ev_n "; done
	done < "$R/etc/enter.conf"
fi
# Whether the process of the folder $1 is the one named $2: the first word of
# its command line that name, and root's child of init, by its status.
ev_zygote() {
	ev_a=
	IFS= read -r -d '' ev_a 2>/dev/null < "$1/cmdline"
	[ "$ev_a" = "$2" ] || return 1
	ev_u=
	ev_pp=
	[ -r "$1/status" ] || return 1
	while read -r ev_k ev_1 ev_2 ev_3 ev_4 ev_rest; do
		case $ev_k in
		Uid:) ev_u="$ev_1 $ev_2 $ev_3 $ev_4" ;;
		PPid:) ev_pp=$ev_1 ;;
		esac
	done 2>/dev/null < "$1/status"
	[ "$ev_u" = '0 0 0 0' ] && [ "$ev_pp" = 1 ]
}
# The candidates by Android's pidof, one program for both names, where reading
# every process's command line took 144 ms on a phone of 836; each one checked
# here all the same. A pidof that finds none, can't run, or answers with no
# process the check takes, and every process is read, so a pidof that misses
# one costs time, never Android's variables.
ev_try() {
	ev_zygote "$1" "$ev_zn" || return 0
	ev_count=$((ev_count + 1))
	ev_zy=$1
}
ev_scan=
ev_pids=$("$BB" pidof zygote64 zygote 2>/dev/null)
ev_zy=
ev_find() {
	for ev_zn in zygote64 zygote; do
		ev_count=0
		if [ -n "$ev_scan" ]; then
			for ev_p in /proc/[0-9]*; do ev_try "$ev_p"; done
		else
			for ev_p in $ev_pids; do
				case $ev_p in *[!0-9]*) continue ;; esac
				ev_try "/proc/$ev_p"
			done
		fi
		[ "$ev_count" = 0 ] || break
	done
}
ev_find
# None among pidof's answers, or no answers: every process is read.
if [ "$ev_count" = 0 ]; then
	ev_scan=1
	ev_find
fi
[ "$ev_count" = 1 ] || ev_zy=
ev_nozygote=1
ev_names=
ev_ipath=
ev_before=$#
for ev_source in ${ev_zy:+"$ev_zy/environ"} "$ev_init"; do
	[ -r "$ev_source" ] || continue
	while IFS= read -r -d '' ev_rec; do
		case $ev_rec in *=*) ;; *) continue ;; esac
		ev_n=${ev_rec%%=*}
		if [ "$ev_n" = PATH ]; then
			[ -n "$ev_ipath" ] || ev_ipath=${ev_rec#*=}
			continue
		fi
		case $ev_want in *" $ev_n "*) ;; *) continue ;; esac
		ev_ok "$ev_n" || continue
		case " $ev_names " in *" $ev_n "*) continue ;; esac
		set -- "$@" "$ev_rec"
		ev_names="$ev_names${ev_names:+ }$ev_n"
	done < "$ev_source"
	[ "$ev_source" = "$ev_init" ] && break
	# zygote's still the one read: a process that ended and left its number to
	# another in between is no source, and what it gave is taken back
	if ev_zygote "$ev_zy" "$ev_zn"; then
		ev_nozygote=
		continue
	fi
	ev_i=0
	for ev_x do
		shift
		[ "$ev_i" -ge "$ev_before" ] || set -- "$@" "$ev_x"
		ev_i=$((ev_i + 1))
	done
	ev_names=
	ev_ipath=
done
ev_nopath=
if [ -z "$ev_ipath" ]; then
	ev_ipath=$ev_default
	ev_nopath=1
fi
ev_path=$R/usr/local/bin:$R/usr/bin:$ev_ipath
set -- "$@" "PATH=$ev_path"
if [ -d "$R/tmp" ]; then
	set -- "$@" "TMPDIR=$R/tmp"
	ev_names="$ev_names${ev_names:+ }TMPDIR"
fi
set -- "$@" "LANG=C.UTF-8"
ev_names="$ev_names${ev_names:+ }LANG"
if [ -n "$U" ]; then
	set -- "$@" "XDG_RUNTIME_DIR=$R/run/user/$U"
	ev_names="$ev_names${ev_names:+ }XDG_RUNTIME_DIR"
fi
