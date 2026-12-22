# enter-rig-door.sh: enter-rig.sh's cases of the door, enter: 1 to 17,
# 40 and 41; sourced by it after its harness, whose helpers these use.

# 1. A nsenter that leaves the door outside init's view: nothing entered.
if run_case 1; then
	: > "$RIG/mutant-nsenter"
	door app 0
	want "not in init's view: exit 1" [ "$rc" = 1 ]
	want "its line says so" has "$RIG/err" "does not stand in init's own view"
	want "nothing made" [ "$(lines "$RIG/log" 'mkdir ')" = 0 ]
	want "no drop" [ "$(drops)" = 0 ]
	want "no shell" [ ! -e "$RIG/final.args" ]
fi
# 2. The door's own word typed by hand outside init's view: nothing entered.
if run_case 2; then
	door app 0 --in-init bin
	want "exit 1" [ "$rc" = 1 ]
	want "its line says so: the shell door's word is none of bionicbox's" has "$RIG/err" "no word '--in-init' here"
	want "no drop" [ "$(drops)" = 0 ]
fi

# 5. A login as the user enter.conf names, from a root shell in init's own view.
if run_case 5; then
	door init 0
	want "exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "silent" [ ! -s "$RIG/err" ]
	want "in init's view already: no nsenter" [ "$(lines "$RIG/log" 'nsenter ')" = 0 ]
	want "no view of its own: nothing mounted" [ "$(lines "$RIG/log" 'mount ')" = 0 ]
	want "one process: nothing of it started again" [ ! -e "$RIG/shells" ]
	want "the drop, with the groups of its file" exact "$RIG/log" "drop :3:3:3003:1023"
	want "the shell, as a login" [ "$(/usr/bin/cat "$RIG/final.args")" = "-l" ]
	want "HOME" has "$RIG/final.env" "HOME=$R/home/sys"
	want "USER" has "$RIG/final.env" "USER=sys"
	want "LOGNAME" has "$RIG/final.env" "LOGNAME=sys"
	want "SHELL" has "$RIG/final.env" "SHELL=$RIG/bin/fakeshell"
	want "PATH: the tree's usr/local/bin and usr/bin, then zygote's, and no more" exact "$RIG/final.env" "PATH=$R/usr/local/bin:$R/usr/bin:/product/bin:/system/bin"
	want "PATH without su's addition" hasnt "$RIG/final.env" "/data/adb/ksu/bin"
	want "Android's own, by name" has "$RIG/final.env" "BOOTCLASSPATH=/apex/a.jar:/apex/b.jar"
	want "TMPDIR the tree's own tmp" has "$RIG/final.env" "TMPDIR=$R/tmp"
	want "and the other" has "$RIG/final.env" "ANDROID_ROOT=/system"
	want "a name of Android's source not on the list left out" hasnt "$RIG/final.env" "VENDOR_ONLY"
	want "nor its loader's" hasnt "$RIG/final.env" "evil.so"
	want "nor its TERM" hasnt "$RIG/final.env" "TERM=linux"
	want "nothing the drop's tool set by itself" hasnt "$RIG/final.env" "CHPST_OWN"
	want "LANG, bionic's one UTF-8 locale" exact "$RIG/final.env" "LANG=C.UTF-8"
	want "etc/environment not read" hasnt "$RIG/final.env" "FROM_PAM_ENV"
	want "nor the user's environment.d" hasnt "$RIG/final.env" "FROM_ENV_D"
	want "nor login.defs' PATH" hasnt "$RIG/final.env" "$RIG/t/files/usr/bin"
	want "XDG_RUNTIME_DIR, the user's own" exact "$RIG/final.env" "XDG_RUNTIME_DIR=$R/run/user/3"
	want "its folder made" has "$RIG/log" "mkdir $R/run/user/3"
	want "the user's" has "$RIG/log" "chown 3:3 $R/run/user/3"
	want "0700" has "$RIG/log" "chmod 0700 $R/run/user/3"
	want "run/user itself 0755" has "$RIG/log" "chmod 0755 $R/run/user"
	want "the caller's terminal" has "$RIG/final.env" "TERM=xterm-256color"
	want "a name of enter.conf's pass" has "$RIG/final.env" "MY_OWN_NAME=1"
	want "nothing of the door's own left" hasnt "$RIG/final.env" "ENTER_"
	want "nothing else of the caller's" hasnt "$RIG/final.env" "FROM_CALLER"
	want "no library path of the caller's" hasnt "$RIG/final.env" "evil-dir"
	want "nor in a program root runs" hasnt "$RIG/log" "LEAK"
	want "init's HOME not taken" hasnt "$RIG/final.env" "HOME=/su-set-this"
	want "in its home" [ "$(/usr/bin/cat "$RIG/final.pwd")" = "$R/home/sys" ]
	want "umask 022, Linux's, not login.defs'" [ "$(/usr/bin/cat "$RIG/final.umask")" = 0022 ]
	want "a normal process for the kernel's pick" [ "$(/usr/bin/cat "$RIG/proc/self/oom_score_adj")" = 0 ]
	want "no home made" [ "$(lines "$RIG/log" 'mkdir '"$R/home")" = 0 ]
	/usr/bin/cp "$RIG/log" /tmp/enter-rig.login.log
fi

# 6. The same from a root shell in another view, as a terminal app's su: into init's view, nothing of its own.
if run_case 6; then
	door app 0
	want "exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "into init's view, one line" [ "$(lines "$RIG/log" "nsenter --mount=$RIG/proc/1/ns/mnt --")" = 1 ]
	want "no view of its own: nothing mounted" [ "$(lines "$RIG/log" 'mount ')" = 0 ]
	want "the drop" has "$RIG/log" "drop :3:3:3003:1023"
	want "the shell" [ "$(/usr/bin/cat "$RIG/final.args")" = "-l" ]
fi

# 7. One command: its words, its output and its exit code are its own.
if run_case 7; then
	door init 0 -c 'echo "to out: $HOME"; echo to-err >&2; exit' 7
	want "the command's exit code, got $rc" [ "$rc" = 7 ]
	want "its output alone on the output" [ "$(/usr/bin/cat "$RIG/out")" = "to out: $R/home/sys" ]
	want "its error line" has "$RIG/err" "to-err"
	want "the command, every word after -c as one" [ "$(/usr/bin/sed -n 2p "$RIG/final.args")" = 'echo "to out: $HOME"; echo to-err >&2; exit 7' ]
	want "a caller's stale ENTER_C never read" hasnt "$RIG/final.args" "stale"
	door init 0 bin -c "printf '%s|' \"a  b\" 'c\$(id)' \"\$(echo sub)\""
	want "quotes, blanks and a dollar travel as typed" [ "$(/usr/bin/cat "$RIG/out")" = 'a  b|c$(id)|sub|' ]
	OWN=$'c\xfe' door init 0 bin -c $'printf %s "a\xffb$MY_OWN_NAME" | /usr/bin/od -An -tx1'
	want "bytes that are no text too, the command's and a handed on value's: $(/usr/bin/cat "$RIG/out")" [ "$(/usr/bin/cat "$RIG/out")" = " 61 ff 62 63 fe" ]
fi

# 8. A first entry: the home made by root, 0700, the table's home/* line, its owner before its mode, its folder's label, skel copied as the user.
if run_case 8; then
	/usr/bin/mkfifo "$R/etc/skel/pipe"
	/usr/bin/mkdir -m 700 "$R/etc/skel/.ssh"
	/usr/bin/ln -s .profile "$R/etc/skel/link"
	door init 0 nobody
	want "a pipe in skel passed over, said" has "$RIG/err" "not copied into the new home, no file, link or folder: $R/etc/skel/pipe"
	want "and not made" [ ! -e "$R/home/nobody/pipe" ]
	want "a folder in skel made with its mode, no setgid bit, as the home has none" [ "$(/usr/bin/stat -c %a "$R/home/nobody/.ssh")" = 700 ]
	want "a link in skel made again" [ "$(/usr/bin/readlink "$R/home/nobody/link")" = .profile ]
	want "exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "mkdir" has "$RIG/log" "mkdir $R/home/nobody"
	want "its mode, the table's 0700, no setgid" has "$RIG/log" "chmod 0700 $R/home/nobody"
	want "its owner" has "$RIG/log" "chown 9999:9999 $R/home/nobody"
	want "the owner before the mode, since chown takes setgid away" [ "$(/usr/bin/grep -n "^chown 9999:9999 $R/home/nobody\$" "$RIG/log" | /usr/bin/cut -d: -f1)" -lt "$(/usr/bin/grep -n "^chmod 0700 $R/home/nobody\$" "$RIG/log" | /usr/bin/cut -d: -f1)" ]
	want "its label its folder's: none set" hasnt "$RIG/log" "setfattr -n security.selinux -v u:object_r:media_rw_data_file:s0 $R/home/nobody"
	want "the drop, with inet where no file lists groups" has "$RIG/log" "drop :9999:9999:3003"
	want "skel copied" [ -f "$R/home/nobody/.profile" ]
	want "HOME" has "$RIG/final.env" "HOME=$R/home/nobody"
	door init 0 nobody
	want "a second entry makes nothing" [ "$(lines "$RIG/log" "mkdir $R/home/nobody")" = 1 ]
	door init 0 9999 -c 'echo $USER'
	want "by its number, the same user" [ "$(/usr/bin/cat "$RIG/out")" = nobody ]
	# a user of etc/passwd alone: by its name and by its number, one name and one home
	printf '%s\n' "alice:x:7777:7777::$R/home/alice:" >> "$R/etc/passwd"
	door init 0 alice -c 'echo "$USER $HOME"'
	want "a name of etc/passwd" [ "$(/usr/bin/cat "$RIG/out")" = "alice $R/home/alice" ]
	want "its number in the drop, and no group etc/group gives it" has "$RIG/log" "drop :7777:7777"
	door init 0 7777 -c 'echo "$USER $HOME"'
	want "by its number, its line's name" [ "$(/usr/bin/cat "$RIG/out")" = "alice $R/home/alice" ]
	door init 0 4321 -c 'echo "$USER $HOME"'
	want "a number with no name anywhere goes by the number" [ "$(/usr/bin/cat "$RIG/out")" = "4321 $R/home/4321" ]
	door init 0 root -c true
	[ -d "$R/root" ] || bad "the rig's root home"
	/usr/bin/rmdir "$R/root"
	door init 0 root -c true
	want "root's home by the table's root line, 700" has "$RIG/log" "chmod 700 $R/root"
fi

# 9. Root: no drop; the same PATH as every user's, as Alpine's.
if run_case 9; then
	door init 0 root
	want "exit 0" [ "$rc" = 0 ]
	want "no su" [ "$(drops)" = 0 ]
	want "HOME" has "$RIG/final.env" "HOME=$R/root"
	want "PATH the same as every user's" exact "$RIG/final.env" "PATH=$R/usr/local/bin:$R/usr/bin:/product/bin:/system/bin"
	want "no ENV_SUPATH" hasnt "$RIG/final.env" "$RIG/t/rootonly"
	want "root's XDG_RUNTIME_DIR" exact "$RIG/final.env" "XDG_RUNTIME_DIR=$R/run/user/0"
	door init 0 shell -c 'echo $PATH'
	want "shell's the same" [ "$(/usr/bin/cat "$RIG/out")" = "$R/usr/local/bin:$R/usr/bin:/product/bin:/system/bin" ]
fi

# 10. Not root: one line, and nothing at all runs.
if run_case 10; then
	door app 2000
	want "exit 1" [ "$rc" = 1 ]
	want "its line" has "$RIG/err" "it is run by root, and this shell is uid 2000"
	want "one line only" [ "$(/usr/bin/wc -l < "$RIG/err")" = 1 ]
	want "no line of root's ran" [ "$(acted)" = 0 ]
	door app 2000 --in-init bin
	want "the door's own word, not root: exit 1" [ "$rc" = 1 ]
	want "nothing ran" [ "$(acted)" = 0 ]
fi

# 11. Words the door refuses, each with nothing run.
if run_case 11; then
	for w in "nosuch" "-c" "bin shell" "--nosuch" "a/b" "-x" "../x" "bin;id"; do
		door init 0 $w
		want "refused: $w" [ "$rc" = 1 ]
		want "nothing ran: $w" [ "$(acted)" = 0 ]
	done
	door init 2 --landed
	want "--landed without its values: exit 1" [ "$rc" = 1 ]
	want "nothing started" [ ! -e "$RIG/final.args" ]
fi

# 12. The guide: every line root would run, and none runs; the same lines a real entry then runs.
if run_case 12; then
	door app 2000 --guide nobody
	want "exit 0 as any user" [ "$rc" = 0 ]
	want "no line of root's ran" [ "$(acted)" = 0 ]
	want "nothing made" [ ! -e "$R/home/nobody" ]
	/usr/bin/sed -n 's/^    //p' "$RIG/err" > "$RIG/guide.lines"
	door init 0 nobody
	want "the real entry: exit 0" [ "$rc" = 0 ]
	n=0
	while IFS= read -r ln; do
		case $ln in
		"nsenter "*|"mkdir "*|"chmod "*|"chown "*|"setfattr "*) g=$ln ;;
		# a rename: none runs since the door writes no users' file
		"mv "*) g=$ln ;;
		*) continue ;;
		esac
		n=$((n + 1))
		has "$RIG/guide.lines" "$g" || bad "a line that ran is not in the guide: $g"
	done < "$RIG/log"
	want "lines compared, the home's mkdir, chown and chmod, run/user's mkdir and chmod, the user's folder's three: $n" [ "$n" = 8 ]
	: > "$RIG/log"
	door app 2000 --guide
	want "the guide shows the way into init's view" has "$RIG/err" "    nsenter --mount=$RIG/proc/1/ns/mnt --"
	want "and ran nothing" [ "$(acted)" = 0 ]
	want "the guide names the drop, as Linux's setpriv takes it" has "$RIG/guide.lines" "setpriv --reuid=9999 --regid=9999 --groups=9999,3003 --"
fi

# 14. Fallbacks that never lock the way in.
if run_case 14; then
	/usr/bin/rm "$RIG/proc/1/environ" "$RIG/proc/700/environ"
	printf '%s\n' 'shell /no/such/shell' >> "$R/etc/enter.conf"
	door init 0 -c 'echo "$PATH|$SHELL|$(umask)"'
	want "exit 0, got $rc" [ "$rc" = 0 ]
	want "Android's default PATH" has "$RIG/out" ":/product/bin:/apex/com.android.runtime/bin:"
	want "said so" has "$RIG/err" "Android's own PATH could not be read"
	want "Android's sh in the missing shell's place" has "$RIG/out" "|$RIG/bin/sh|"
	want "said so too" has "$RIG/err" "goes in its place"
	um=$(/usr/bin/cat "$RIG/out")
	want "umask 022" umask_is "${um##*|}" 022
	# no shell named anywhere: busybox's sh at usr/bin/sh, Android's without it
	/usr/bin/sed -i '/^shell /d' "$R/etc/enter.conf"
	door init 0 -c 'echo "$SHELL"'
	want "no usr/bin/sh in the tree: Android's" [ "$(/usr/bin/cat "$RIG/out")" = "$RIG/bin/sh" ]
	want "said so" has "$RIG/err" "the shell $R/usr/bin/sh is not there"
	/usr/bin/ln -s "$RIG/bin/sh" "$R/usr/bin/sh"
	door init 0 -c 'echo "$SHELL"'
	want "usr/bin/sh, busybox's, the default" [ "$(/usr/bin/cat "$RIG/out")" = "$R/usr/bin/sh" ]
	want "nothing said of the shell" hasnt "$RIG/err" "the shell $R/usr/bin/sh"
fi

# 15. Values: whom enter alone enters, root or the last user line's; no umask nor ceiling from PAM's or shadow's files.
if run_case 15; then
	printf '%s\n' 'user bin' 'user nobody' >> "$R/etc/enter.conf"
	before=$(ulimit -u)
	printf '%s\n' '# pam_limits' "*	-	nproc	$((before - 10))" > "$R/etc/security/limits.conf"
	door init 0 -c 'echo "$USER $(umask)"'
	want "the last user line's, and Linux's umask, not login.defs'" [ "$(/usr/bin/cat "$RIG/out")" = "nobody 0022" ]
	want "no ceiling from limits.conf" [ "$(/usr/bin/cat "$RIG/final.nproc")" = "$before" ]
	door init 0 bin -c true
	want "the binds in the new default's home, which has none: said, not made" [ "$(/usr/bin/grep -c "$RIG/tu/projects" "$RIG/mounts")" = 0 ]
	/usr/bin/sed -i '/^user /d' "$R/etc/enter.conf"
	door init 0 -c 'echo "$USER $HOME"'
	want "no user line: root, in its home" [ "$rc $(/usr/bin/cat "$RIG/out")" = "0 root $R/root" ]
	want "no drop" hasnt "$RIG/log" "drop :0:"
fi

# 17. This entry's shell, as su's -s.
if run_case 17; then
	door init 0 --shell "$RIG/bin/sh" bin -c 'echo "via $0"'
	want "exit 0, got $rc: $(/usr/bin/head -2 "$RIG/err")" [ "$rc" = 0 ]
	want "run by the shell named, not the configured one" [ ! -e "$RIG/final.args" ]
	want "its output" has "$RIG/out" "via "
	want "nothing of the door's own left in it" [ "$(door init 0 --shell "$RIG/bin/sh" bin -c 'echo "${ENTER_SHELL-none}"'; /usr/bin/cat "$RIG/out")" = none ]
	for w in "relative/sh" "/a b" "/x/../y"; do
		door init 0 --shell "$w" bin -c true
		want "a shell refused: $w" [ "$rc" = 1 ]
	done
fi

# 40. The drop read back: a chpst that keeps root, or adds a group of root's,
# ends the entry before anything of the user's runs; the plain drop goes on.
if run_case 40; then
	door init 0 -c 'echo ran > '"$RIG"'/ran40'
	want "the plain drop: exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "the plain drop: the command ran" [ -e "$RIG/ran40" ]
	/usr/bin/rm -f "$RIG/ran40"
	: > "$RIG/mutant-chpst-keeps-root"
	door init 0 -c 'echo ran > '"$RIG"'/ran40'
	want "a chpst that keeps root: exit 1, got $rc" [ "$rc" = 1 ]
	want "a chpst that keeps root: said" has "$RIG/err" "did not drop as the door asked"
	want "a chpst that keeps root: the command did not run" [ ! -e "$RIG/ran40" ]
	/usr/bin/rm -f "$RIG/mutant-chpst-keeps-root"
	: > "$RIG/mutant-chpst-adds-group"
	door init 0 -c 'echo ran > '"$RIG"'/ran40'
	want "a chpst that adds a group: exit 1, got $rc" [ "$rc" = 1 ]
	want "a chpst that adds a group: said" has "$RIG/err" "groups 3 3003 1023 1007"
	want "a chpst that adds a group: the command did not run" [ ! -e "$RIG/ran40" ]
	/usr/bin/rm -f "$RIG/mutant-chpst-adds-group"
fi

# 41. The door reached through a link under another name, in another folder,
# absolute or relative: it finds its root by its own real path.
if run_case 41; then
	/usr/bin/mkdir -p "$RIG/elsewhere"
	/usr/bin/ln -s "$R/usr/bin/enter" "$RIG/elsewhere/e"
	DOORPATH=$RIG/elsewhere/e door app 0 -c 'echo "$USER $HOME"'
	want "by a link elsewhere: exit 0, got $rc: $(/usr/bin/head -3 "$RIG/err")" [ "$rc" = 0 ]
	want "the user of the real root's enter.conf, its home there" [ "$(/usr/bin/cat "$RIG/out")" = "sys $R/home/sys" ]
	/usr/bin/ln -s ../root/usr/bin/enter "$RIG/elsewhere/rel"
	DOORPATH=$RIG/elsewhere/rel door init 0 root -c 'echo "$USER $HOME"'
	want "by a relative link: exit 0, got $rc" [ "$rc" = 0 ]
	want "root, its home under the real root" [ "$(/usr/bin/cat "$RIG/out")" = "root $R/root" ]
fi
