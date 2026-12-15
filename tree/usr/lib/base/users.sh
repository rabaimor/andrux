# users.sh: the system's users, read from etc/passwd and etc/group under the
# system's root, in Linux's own formats:
#   etc/passwd  name:x:number:group:comment:home:shell
#   etc/group   name:x:number:member,member
# Read as root by usr/sbin/enter, to enter a user, and by anything else that
# must know the same users, as an ssh door's starter will: one reading for
# all, so a line the one takes the others take too. Sourced with R, the system's
# root, BB, the base's busybox, every tool's, CR, a carriage return, NL, a
# line break, and say, which shows a line, set by the part that reads it. A line it can't take is passed over, said,
# so a bad line never locks the way in. An empty shell field means the
# system's default.
# Neither file is shipped: the installer writes both once, from Android's
# own ids, usr/sbin/base-layout's words passwd and group, and never again;
# the door adds a user's lines with its home, pw_add below, and andrux's
# useradd will add its users' the same way.

# Whether the fields of one line of etc/passwd are each one the door takes:
# pwbad says why not, or is empty.
pw_check() { # pw_check name x number group comment home shell
	pwbad=
	case $1 in ''|.*|-*|*[!A-Za-z0-9._-]*) pwbad="its name, '$1', is no plain name" ;; esac
	case $3 in ''|0?*|*[!0-9]*) pwbad="its number, '$3', is none" ;; esac
	case $4 in ''|0?*|*[!0-9]*) pwbad="its group, '$4', is no number" ;; esac
	case $6 in /*) ;; *) pwbad="its home, '$6', is no full path" ;; esac
	case $6 in */|*//*|*..*|*[!A-Za-z0-9._/-]*) pwbad="its home, '$6', holds a character or a form a line would take apart" ;; esac
	case $7 in ''|/*) ;; *) pwbad="its shell, '$7', is no full path" ;; esac
	case $7 in *//*|*..*|*[!A-Za-z0-9._/-]*) pwbad="its shell, '$7', holds a character or a form a line would take apart" ;; esac
	[ -z "$pwbad" ]
}

# A line of etc/passwd, by its name, pw_find name NAME, or by its number,
# pw_find uid NUMBER: the first that holds it whose every field is taken;
# pwn, pwu, pwg, pwh and pws its name, number, group, home and shell.
pw_find() {
	pwn=
	pwu=
	pwg=
	pwh=
	pws=
	[ -r "$R/etc/passwd" ] || return 1
	while IFS=: read -r pa pb pc pd pe pf pg || [ -n "$pa" ]; do
		pg=${pg%"$CR"}
		case $1 in name) [ "$pa" = "$2" ] || continue ;; *) [ "$pc" = "$2" ] || continue ;; esac
		if ! pw_check "$pa" "$pb" "$pc" "$pd" "$pe" "$pf" "$pg"; then
			say "[!] $R/etc/passwd: the line of '$pa' is passed over: $pwbad"
			continue
		fi
		pwn=$pa
		pwu=$pc
		pwg=$pd
		pwh=$pf
		pws=$pg
		return 0
	done < "$R/etc/passwd"
	return 1
}

# The groups of etc/group whose members name $1, but its own group, $2: grs,
# their numbers, one word each.
gr_of() {
	grs=
	[ -r "$R/etc/group" ] || return 0
	while IFS=: read -r ga gb gc gd || [ -n "$ga" ]; do
		gd=${gd%"$CR"}
		case ,$gd, in *",$1,"*) ;; *) continue ;; esac
		case $gc in ''|0?*|*[!0-9]*) say "[!] $R/etc/group: the group '$ga' is passed over: its number, '$gc', is none"; continue ;; esac
		[ "$gc" = "$2" ] || grs="$grs $gc"
	done < "$R/etc/group"
}

# ------------------------------------------------------------------ writing
# Both files are locked as shadow's own tools lock them, read in shadow
# 4.20.0's lib/commonio.c, so a useradd of andrux's, or shadow's, waits on
# the same files: FILE.lock, a second name made by ln for FILE.<pid>, which
# holds the locker's pid and nothing after it, and which ln can't make while
# the lock is there. A lock whose pid runs no process is left over and taken
# away. Shadow built on a libc with lckpwdf, glibc's, also takes
# etc/.pwd.lock first, which no shell can, so the two meet by FILE.lock. Each file is written anew beside it, FILE+, given its owner
# and mode, and renamed over it, so a reader sees the old file or the
# new one, whole. Neither file is made here: a missing one is the
# installer's. Every way out lets both locks go: the door's pid lives on as
# the session, so a lock it kept would never look left over.

us_out() { printf '%s\n' "$1"; }
us_outn() { printf '%s' "$1"; }

# us_lock FILE: this shell holds FILE.lock; 1 after five tries, a second
# apart while another holds it.
us_lock() {
	ul_t=$1.$$
	"$BB" rm -f "$ul_t"
	# the pid alone: shadow's tools take a lock with anything after the number
	# for one they can't judge, and give up
	us_outn "$$" 2>/dev/null > "$ul_t" || { "$BB" rm -f "$ul_t"; return 1; }
	ul_n=0
	while [ "$ul_n" -lt 5 ]; do
		ul_n=$((ul_n + 1))
		if "$BB" ln "$ul_t" "$1.lock" 2>/dev/null; then
			"$BB" rm -f "$ul_t"
			return 0
		fi
		# no lock there: ln failed for another reason, or its holder let go
		# just now; tried again at once, with no wait
		[ -e "$1.lock" ] || [ -L "$1.lock" ] || continue
		ul_p=
		read -r ul_p 2>/dev/null < "$1.lock"
		case $ul_p in
		''|*[!0-9]*) ;;
		*) if [ ! -d "/proc/$ul_p" ]; then "$BB" rm -f "$1.lock"; continue; fi ;;
		esac
		[ "$ul_n" -ge 5 ] || "$BB" sleep 1
	done
	"$BB" rm -f "$ul_t"
	return 1
}
us_unlock() { "$BB" rm -f "$1.lock"; }

# us_put FILE: $us_text written into FILE+, given FILE's own owner and
# mode, as shadow's tools give a file they write anew, its label the one
# every file made in etc takes; renamed over FILE; FILE+ taken away again
# when a step fails.
us_put() {
	"$BB" rm -f "$1+"
	up_o=$("$BB" stat -c %u:%g "$1" 2>/dev/null) || up_o=
	up_m=$("$BB" stat -c %a "$1" 2>/dev/null) || up_m=
	if [ -n "$up_o" ] && [ -n "$up_m" ] && us_out "${us_text%"$NL"}" 2>/dev/null > "$1+" &&
		"$BB" chown "$up_o" "$1+" && "$BB" chmod "$up_m" "$1+" && "$BB" mv -f "$1+" "$1"; then
		return 0
	fi
	"$BB" rm -f "$1+"
	return 1
}

# pw_add NAME NUMBER GROUP HOME:
# the user's lines where the files lack them: NAME:x:NUMBER:GROUP::HOME: in
# etc/passwd, unless a line there holds the name or the number, taken or
# not; NAME:x:GROUP: in etc/group, unless a line holds the name or the
# number; and NAME among the members of the line numbered 3003, inet, which
# the door gives a user no line lists, so its first entry and every later
# one agree. etc/group is written first: when etc/passwd's rename fails
# after it, the next entry adds what is missing and nothing twice. 0 when
# nothing was missing or all was written; 2 when a file is not there as a
# file, the installer's; 1 when a lock or a step failed, pwwhy saying which.
pw_add() {
	pwwhy=
	for pa_f in passwd group; do
		if [ -L "$R/etc/$pa_f" ] || [ ! -f "$R/etc/$pa_f" ]; then
			pwwhy="$R/etc/$pa_f is not there as a file, the installer's to write"
			return 2
		fi
	done
	if ! us_lock "$R/etc/passwd"; then pwwhy="$R/etc/passwd is locked by another"; return 1; fi
	if ! us_lock "$R/etc/group"; then
		us_unlock "$R/etc/passwd"
		pwwhy="$R/etc/group is locked by another"
		return 1
	fi
	pw_add_locked "$@"
	pa_rc=$?
	us_unlock "$R/etc/group"
	us_unlock "$R/etc/passwd"
	return $pa_rc
}
pw_add_locked() {
	# read again under the locks: another entry may have added the lines since
	pa_pw=
	pa_pwnew=1
	while IFS= read -r ln || [ -n "$ln" ]; do
		pa_pw="$pa_pw$ln$NL"
		pa_a=${ln%%:*}
		pa_r=${ln#*:}
		pa_r=${pa_r#*:}
		if [ "$pa_a" = "$1" ] || [ "${pa_r%%:*}" = "$2" ]; then pa_pwnew=0; fi
	done < "$R/etc/passwd"
	pa_gr=
	pa_grnew=0
	pa_own=0
	while IFS= read -r ln || [ -n "$ln" ]; do
		pa_a=${ln%%:*}
		pa_r=${ln#*:}
		pa_r=${pa_r#*:}
		pa_c=${pa_r%%:*}
		if [ "$pa_a" = "$1" ] || [ "$pa_c" = "$3" ]; then pa_own=1; fi
		if [ "$pa_c" = 3003 ]; then
			ln=${ln%"$CR"}
			case $pa_r in
			*:*)
				pa_m=${pa_r#*:}
				pa_m=${pa_m%"$CR"}
				case ,$pa_m, in
				*",$1,"*) ;;
				,,) ln="$ln$1"; pa_grnew=1 ;;
				*) ln="$ln,$1"; pa_grnew=1 ;;
				esac ;;
			*) ln="$ln:$1"; pa_grnew=1 ;;
			esac
		fi
		pa_gr="$pa_gr$ln$NL"
	done < "$R/etc/group"
	if [ "$pa_own" = 0 ]; then
		pa_gr="$pa_gr$1:x:$3:$NL"
		pa_grnew=1
	fi
	if [ "$pa_grnew" = 1 ]; then
		us_text=$pa_gr
		if ! us_put "$R/etc/group"; then
			pwwhy="$R/etc/group could not be written anew"
			return 1
		fi
	fi
	if [ "$pa_pwnew" = 1 ]; then
		us_text="$pa_pw$1:x:$2:$3::$4:$NL"
		if ! us_put "$R/etc/passwd"; then
			pwwhy="$R/etc/passwd could not be written anew"
			return 1
		fi
	fi
	return 0
}
