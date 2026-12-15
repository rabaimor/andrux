# users.sh: the system's users, read from etc/passwd and etc/group under the
# system's root, in Linux's own formats:
#   etc/passwd  name:x:number:group:comment:home:shell
#   etc/group   name:x:number:member,member
# Read as root by usr/bin/enter, to enter a user, and by anything else that
# must know the same users, as an ssh door's starter will: one reading for
# all, so a line the one takes the others take too. Sourced with R, the system's
# root, BB, the base's busybox, every tool's, CR, a carriage return, NL, a
# line break, and say, which shows a line, set by the part that reads it. A line it can't take is passed over, said,
# so a bad line never locks the way in. An empty shell field means the
# system's default.
# Neither file is written here: the installer writes both once, from
# Android's own ids, usr/bin/base-layout's words passwd and group, and
# shadow's own useradd adds a user's lines; Android's other users, apps among
# them, are answered by the users' library and written nowhere.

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
