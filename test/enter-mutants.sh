#!/bin/bash
# enter-mutants.sh: a case of enter-rig.sh, or of sshd-rig.sh, counts only once
# a tree with its guarding line taken out fails it. Each row: a line taken out
# of a copy of the tree, the case that must then fail, and its rig, enter-rig
# without a word. Run inside the same capped scope as the rigs:
#   systemd-run --user --scope -q -p TasksMax=300 -p MemoryMax=1G timeout 600 bash test/enter-mutants.sh
# Under another shell than bash, as the rig: RIG_SH, its full path, handed to
# the rig and parsing each mutant, as RIG_SH=/usr/bin/mksh.
set -u
PATH=/usr/bin
export PATH
HERE=$(cd "$(/usr/bin/dirname "$0")/.." && pwd -P)
SH_FORM=${RIG_SH:-/bin/bash}
[ -f "$SH_FORM" ] && [ -x "$SH_FORM" ] || { echo "the shell $SH_FORM is not there or can't be run: nothing ran"; exit 2; }
M=/tmp/enter-mutant.$$
bad=0
row() { # row <name> <case> <sed program> [the file under tree/, the door without it] [the rig, enter-rig without it]
	f=${4:-usr/bin/enter}
	rig=${5:-enter-rig}
	/usr/bin/rm -rf "$M"
	/usr/bin/cp -R "$HERE/tree" "$M"
	/usr/bin/sed -i -e "$3" "$M/$f"
	if /usr/bin/cmp -s "$M/$f" "$HERE/tree/$f"; then echo "MUTANT NOT MADE: $1"; bad=1; return; fi
	if ! "$SH_FORM" -n "$M/$f"; then echo "MUTANT DOES NOT PARSE: $1"; bad=1; return; fi
	if RIG_TREE=$M RIG_SH=$SH_FORM /bin/bash "$HERE/test/$rig.sh" "$2" > "$M.out" 2>&1; then
		echo "NOT CAUGHT: $1, $rig's case $2 passed without it"; bad=1
	else
		echo "caught: $1, by $rig's case $2: $(/usr/bin/grep -c '^FAIL' "$M.out") checks failed"
	fi
}
row "the check that the door stands in init's view" 1 '/\[ "\$vnow" = "\$vinit" \] ||/,+1d'
row "the door goes into init's view from another" 6 's/^\tif \[ "\$vme" = "\$vinit" \]; then$/\tif true; then/'
# The door's own names are kept out of the session by stage 3's env -i, its row
# below; the line that unsets them there is no guard of its own since.
row "HOME set again after the drop" 5 '/^\tHOME=\$ENTER_HOME$/d'
row "PATH set again after the drop" 5 '/^\tPATH=\$ENTER_PATH$/d'
row "the refusal of any caller but root" 10 '/^if \[ "\$guide" = 0 \] && \[ "\$me" != 0 \]; then$/,+2d'
row "the caller's environment left behind before any tool runs" 5 's/exec "\$BB" env -i ENTER_DOOR=clean "\$@"/exec "$BB" env ENTER_DOOR=clean "$@"/'
row "the door's proof of its own path in init's view" 20 '/^\t\[ "\/proc\/1\/root\$self" -ef "\$self" \] ||$/,+1d'
row "the boot entry's proof of its own path" 21 '/^\t\[ "\/proc\/1\/root\$self" -ef "\$self" \] || die/d' usr/bin/initrc
row "the boot entry's refusal of any caller but root" 19 '/^\[ "\$me" = 0 \] || die "as root only/d' usr/bin/initrc
row "the default user of enter.conf" 15 's/^\tif key "\$C" user; then D=\$val; fi$/\t:/'
row "a new boot only when initrc mounted run" 18 's/^\t\[ "\$p" != run \] || newboot=1$/\t:/' usr/bin/initrc
row "a RAM folder already mounted left as it is" 43 '/is a RAM folder already: left as it is"$/{n;s/^\t\tcontinue$/\t\t:/;}' usr/bin/initrc
row "a RAM folder's label from the table" 18 's/ || ! "\$BB" setfattr -n security.selinux -v "\$tl" "\$R\/\$p"; then$/; then/' usr/bin/initrc
row "/dev/shm left as it is when mounted" 43 's/^if mounted \/dev\/shm; then$/if false; then/' usr/bin/initrc
row "a valid machine-id kept" 43 's/^if \[ "\${#mid}" != 32 \]; then$/if true; then/' usr/bin/initrc
row "a RAM folder unmounted again when its label fails" 43 '/^\t\t"\$BB" umount "\$R\/\$p"$/d' usr/bin/initrc
row "a half-made home taken away again" 25 '/^\t\t\t"\$BB" rmdir "\$H"/d'
row "the boot entry's own word proven in init's view" 27 '/^\t\[ "\$ininit" = 0 \] || die/d' usr/bin/initrc
row "a number is digits alone" 29 '/^\tcase \$user in 0?\*|\[0-9\]\*\[!0-9\]\*) die/d'
row "Android's own variables taken by the list's names alone" 5 '/^\t\tcase \$ev_want in \*" \$ev_n "\*) ;; \*) continue ;; esac$/d' usr/lib/base/environ.sh
row "no name a session may not take, whatever list names it" 30 '/^\t\tev_ok "\$ev_n" || continue$/d' usr/lib/base/environ.sh
row "zygote counted only with root's four numbers" 39 "s/^\t\[ \"\\\$ev_u\" = '0 0 0 0' \] \&\& \[ \"\\\$ev_pp\" = 1 \]\$/\t[ \"\$ev_pp\" = 1 ]/" usr/lib/base/environ.sh
row "zygote counted only as init's own child" 39 "s/^\t\[ \"\\\$ev_u\" = '0 0 0 0' \] \&\& \[ \"\\\$ev_pp\" = 1 \]\$/\t[ \"\$ev_u\" = '0 0 0 0' ]/" usr/lib/base/environ.sh
row "zygote counted only by its own name" 39 '/^\t\[ "\$ev_a" = "\$2" \] || return 1$/d' usr/lib/base/environ.sh
row "two of one name are no source" 39 '/^\[ "\$ev_count" = 1 \] || ev_zy=$/d' usr/lib/base/environ.sh
row "zygote, the 32-bit one, when no zygote64 runs" 39 's/^\tfor ev_zn in zygote64 zygote; do$/\tfor ev_zn in zygote64; do/' usr/lib/base/environ.sh
row "a zygote that ended while read gives nothing" 39 's/^\tif ev_zygote "\$ev_zy" "\$ev_zn"; then$/\tif :; then/' usr/lib/base/environ.sh
row "init's file read when no zygote is" 39 's/^for ev_source in \${ev_zy:+"\$ev_zy\/environ"} "\$ev_init"; do$/for ev_source in ${ev_zy:+"$ev_zy\/environ"}; do/' usr/lib/base/environ.sh
row "no socket of zygote's, whatever list names it" 39 's/|ANDROID_SOCKET_\*)/)/' usr/lib/base/environ.sh
row "the door says when zygote's environment was not read" 39 '/^\t\t\[ -z "\$ev_nozygote" \] || say/d'
row "every process read when pidof finds no zygote" 39 's/^if \[ "\$ev_count" = 0 \]; then$/if false; then/' usr/lib/base/environ.sh
row "a name Android hands keeps Android's value over the caller's" 30 '/^\t\t\tcase " \$ev_names \$passed " in \*" \$name "\*) continue ;; esac$/d'
row "the session's environment handed whole, by env -i" 5 's|"\$BB" env -i "\$@" "SHELL=|"$BB" env "$@" "SHELL=|'
row "dinit started with the one environment, by env -i" 18 's/"\$BB" env -i "\$@" \$cmd/"$BB" env "$@" $cmd/' usr/bin/initrc
row "the boot entry starts itself again with an empty environment" 18 's/exec "\$BB" env -i INITRC=clean/exec "$BB" env INITRC=clean/' usr/bin/initrc
row "a passwd line's home a full path" 33 '/^\tcase \$6 in \/\*) ;; \*) pwbad=/d' usr/lib/base/users.sh
row "a passwd line's number digits alone" 33 '/^\tcase \$3 in .*pwbad="its number/d' usr/lib/base/users.sh
row "a group by its members alone" 33 '/^\t\tcase ,\$gd, in \*",\$1,"\*) ;; \*) continue ;; esac$/d' usr/lib/base/users.sh
row "a group line's number digits alone" 33 '/^\t\tcase \$gc in .*say/d' usr/lib/base/users.sh
row "etc/passwd before Android's own names" 33 's/^\t\*\[!0-9\]\*) if pw_find name "\$user"; then PW=1; fi ;;$/\t*[!0-9]*) ;;/'
row "inet for a user etc/passwd doesn't list" 33 's/^\t\tgl="\$gl 3003"$/\t\t:/'
row "a listed user's groups from etc/group" 33 '/^\t\tfor d in \$grs; do gl="\$gl \$d"; done$/d'
row "its line's home" 33 's/^\tif \[ -n "\$PH" \]; then$/\tif false; then/'
row "its line's shell" 33 's/^\t\tif \[ -n "\$pwsh" \]; then$/\t\tif false; then/'
S=usr/lib/base/sshd/start
row "the drop read back" 40 's/^\t\t\[ "\$dropped" = 1 \] || die/\t\t: || die/'
row "the groups held read back" 40 '/^\t\tfor x in \$hs; do case \$ia in/d'
row "the ids the drop asked handed on" 40 's| "ENTER_IDS=\$U \$G \$gl" | |'
# layout-rig takes no case: the whole rig runs, 0 standing for it
row "a users' file written only when missing" 0 's/put "\[ -e \$P \] || \[ -L \$P \] || /put "[ -L $P ] || /' usr/bin/base-layout layout-rig
row "a users' file never written through a link" 0 's/ || \[ -L \$P \] || / || /' usr/bin/base-layout layout-rig
row "an empty users' file never moved into place" 0 's/put "\[ ! -s \$P.new \] || mv -n/put "mv -n/' usr/bin/base-layout layout-rig
row "root enters the door itself, no ssh" 6 's/^if \[ "\$me" = 0 \]; then$/if false; then/' usr/bin/su su-rig
row "any other user: refused while nothing listens" 1 's/^if \[ "\$listening" = 0 \] && \[ "\$guide" = 0 \]; then$/if false; then/' usr/bin/su su-rig
row "any other user: ssh by its own path, never PATH's" 1 's|^ssh=\$R/usr/bin/ssh$|ssh=ssh|' usr/bin/su su-rig
row "any other user: the folder kept by device and inode" 2 's/^\t\[ -z "\$dirid" \] || keep=/\t: || keep=/' usr/bin/su su-rig
row "the door's root from its real path, through a link under another name" 41 's/\[ ! -x "\$cl_b" \] || self=/: || self=/'
row "TMPDIR the tree's own tmp" 5 '/^\tset -- "\$@" "TMPDIR=\$R\/tmp"$/d' usr/lib/base/environ.sh
row "the session enters su's folder" 37 's/^\t\tif ! cd "\$dir" 2>\/dev\/null; then$/\t\tif true; then/'
row "--dir handed into init's view" 37 '/^\[ -z "\$dir" \] || set -- "\$@" --dir "\$dir" --dir-id "\$dirid"$/d'
row "--dir handed to the user's part" 37 '/^\t\t\[ -z "\$dir" \] || set -- "\$@" "ENTER_DIR=\$dir" "ENTER_DIRID=\$dirid"$/d'
row "--dir a full path alone" 37 's/case \$dir in \/\*) ;; \*) die/case $dir in *) ;; \/*) die/'
row "the same folder by device and inode, or home" 37 's/^\t\telif \[ "\$("\$BB" stat -c %d:%i \. 2>\/dev\/null)" != "\$dirid" \]; then$/\t\telif false; then/'
row "--dir's folder read in the caller's view" 37 's/^\tdirid=\$("\$BB" stat -c %d:%i "\$dir" 2>\/dev\/null) || dirid=$/\tdirid=/'
row "Linux's umask for a session" 5 '/^\tumask 022$/d'
row "the boot entry's one umask" 18 '/^umask 022$/d' usr/bin/initrc
row "LANG for every session" 5 '/^set -- "\$@" "LANG=C.UTF-8"$/d' usr/lib/base/environ.sh
row "XDG_RUNTIME_DIR for a user" 5 '/^\tset -- "\$@" "XDG_RUNTIME_DIR=/d' usr/lib/base/environ.sh
row "no XDG_RUNTIME_DIR for every user alike" 18 's/^if \[ -n "\$U" \]; then$/if :; then/' usr/lib/base/environ.sh
row "the tree's usr/local/bin on PATH" 5 's|^ev_path=\$R/usr/local/bin:|ev_path=|' usr/lib/base/environ.sh
row "the user's run/user folder made by the door" 5 's/^\tif \[ ! -d "\$R\/run\/user\/\$U" \]; then$/\tif false; then/'
row "run/user made by the door when missing" 5 's/^\tif \[ ! -d "\$R\/run\/user" \]; then$/\tif false; then/'
row "a home's mode the table's home/* line" 8 's/^\t\t\t\[ "\$tp" != "\$hk" \] || hm=\$tmo$/\t\t\t:/'
row "root's home by the table's root line" 8 '/^\t\t\[ "\$U" != 0 \] || hk=root$/d'
row "a home's owner before its mode" 8 's/doit "\$BB" chown "\$U:\$G" "\$H" || ! doit "\$BB" chmod "\$hm" "\$H"/doit "$BB" chmod "$hm" "$H" || ! doit "$BB" chown "$U:$G" "$H"/'
row "busybox's sh the default shell" 14 's|^\t\[ -n "\$sh" \] \|\| sh=\$R/usr/bin/sh$|\t[ -n "$sh" ] \|\| sh=/system/bin/sh|'
row "tmp in RAM only by fstab's word" 18 's/^ram=run$/ram="run tmp"/' usr/bin/initrc
row "fstab's tmp line by its path and type" 44 's/^\t\t\[ "\$f_p" = "\$R\/tmp" \] && \[ "\$f_t" = tmpfs \] || continue$/\t\t:/' usr/bin/initrc
row "fstab's options added for tmp" 44 's/^\t\[ "\$p" != tmp \] || \[ "\$ft" = defaults \] || o=\$o,\$ft$/\t:/' usr/bin/initrc
row "fstab's options checked" 44 '/etc\/fstab.s options for \$R\/tmp, /d' usr/bin/initrc
row "run/user at a new boot" 18 's/^if \[ "\$newboot" = 1 \] || \[ ! -d "\$R\/run\/user" \]; then$/if false; then/' usr/bin/initrc
row "sshd's environment written" 18 "s/^\tsshenv ''\$/\t:/" usr/bin/initrc
row "sys as AOSP's table where Android names no 3" 0 '/^\t\tif \[ "\$un" = sys \] && \[ -z "\$uu\$ug\$ugn" \]; then/d' usr/bin/base-layout layout-rig
row "a default user sshd: its own line, Alpine's left out" 0 's/case " \$ufseen " in \*" sshd "\*) ;; \*)/case x in x)/' usr/bin/base-layout layout-rig
row "a group already 65533: no nogroup beside it" 0 '/case \$ufgs in \*" \${ux#\*:} "\*) continue ;; esac/d' usr/bin/base-layout layout-rig
row "and its own group, Alpine's sshd group left out" 0 '/case \$ufg in "\${ux%%:\*}":\*|/d' usr/bin/base-layout layout-rig
row "sys the default user" 5 's/^\tD=sys$/\tD=bin/'
/usr/bin/rm -rf "$M" "$M.out"
[ "$bad" = 0 ] && echo "enter-mutants: every mutant caught, under $SH_FORM" || echo "enter-mutants: a mutant went through, under $SH_FORM"
[ "$bad" = 0 ]
