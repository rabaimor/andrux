# enter-rig-users.sh: enter-rig.sh's cases of the users and their homes:
# 25, 28, 29, 33, 35 and 37; sourced by it after the boot entry's cases.

# 25. A home that can't be finished is taken away again, so the next entry makes it whole.
if run_case 25; then
	: > "$RIG/mutant-chown-fails"
	door init 0 nobody
	want "exit 1" [ "$rc" = 1 ]
	want "taken away again" [ ! -e "$R/home/nobody" ]
	/usr/bin/rm "$RIG/mutant-chown-fails"
	door init 0 nobody -c 'echo in'
	want "the next entry makes it whole" [ "$(/usr/bin/cat "$RIG/out")" = in ]
	want "with its skel" [ -f "$R/home/nobody/.profile" ]
fi

# 28. A file that would lock the way in: the user line's name gone bad.
if run_case 28; then
	printf 'user bin\r\n' >> "$R/etc/enter.conf"
	door init 0 -c 'echo "$USER"'
	want "a carriage return in the default user's file" [ "$(/usr/bin/cat "$RIG/out")" = bin ]
	printf '%s\n' 'user no such/name' >> "$R/etc/enter.conf"
	door init 0 root -c 'echo "$USER"'
	want "a bad default never stops a named user" [ "$(/usr/bin/cat "$RIG/out")" = root ]
	door init 0 -c 'echo "$USER"'
	want "and root goes in its place" [ "$(/usr/bin/cat "$RIG/out")" = root ]
	want "saying so" has "$RIG/err" "root goes in its place"
fi

# 29. A number is digits alone.
if run_case 29; then
	for w in 0x0 5k 010 00 2x; do
		door init 0 "$w" -c true
		want "refused: $w" [ "$rc" = 1 ]
		want "by its own line: $w" has "$RIG/err" "no user's number"
		want "nothing ran: $w" [ "$(acted)" = 0 ]
	done
	door init 0 0 -c 'echo "$USER"'
	want "0 itself is root" [ "$(/usr/bin/cat "$RIG/out")" = root ]
fi

# 33. andrux's own users: etc/passwd first, by name and by number, with its
# line's home, shell and group; etc/group's members; Android's own id for a
# user it doesn't list; a line it can't take passed over, said, and the way
# in kept.
if run_case 33; then
	standin lineshell 'printf "%s\n" "$@" > "$RIG/final.args"
/usr/bin/env > "$RIG/final.env"
echo "$PWD" > "$RIG/final.pwd"
if [ "$1" = "-c" ]; then exec /bin/bash -c "$2"; fi
exit 0'
	/usr/bin/mkdir -p "$R/srv"
	printf '%s\n' "nobody:x:6666:6666::$R/home/nobody:" "radio:x:5555:5555:its own home and shell:$R/srv/radio:$RIG/bin/lineshell" "zed:x:12a:12::$R/home/zed:" >> "$R/etc/passwd"
	printf '%s\n' 'staff:x:50:radio,alice' 'audio:x:1005:sys' 'badgrp:x:x1:radio' >> "$R/etc/group"
	door init 0 nobody -c 'echo "$USER $HOME"'
	want "a name Android knows, etc/passwd's line first" [ "$(/usr/bin/cat "$RIG/out")" = "nobody $R/home/nobody" ]
	want "its line's number in the drop, not Android's 9999" has "$RIG/log" "drop :6666:6666"
	door init 0 radio -c 'echo "$USER $HOME"'
	want "its line's home, made at the first entry" [ "$(/usr/bin/cat "$RIG/out")" = "radio $R/srv/radio" ]
	want "the home made where its line says" has "$RIG/log" "mkdir $R/srv/radio"
	want "its line's shell over every user's" has "$RIG/final.env" "SHELL=$RIG/bin/lineshell"
	want "the groups whose members name it, and no inet" has "$RIG/log" "drop :5555:5555:50"
	want "a group line it can't take: said" has "$RIG/err" "the group 'badgrp' is passed over"
	door init 0 5555 -c 'echo "$USER"'
	want "by its number, its line" [ "$(/usr/bin/cat "$RIG/out")" = radio ]
	door init 0 sys -c true
	want "sys's groups from etc/group, in its order" has "$RIG/log" "drop :3:3:3003:1023:1005"
	door init 0 system -c 'echo "$USER $SHELL"'
	want "a line whose shell is nologin, no one's yet: root enters it by the default shell" [ "$(/usr/bin/cat "$RIG/out")" = "system $RIG/bin/fakeshell" ]
	door init 0 4321 -c true
	want "a number no line lists: its own group and inet" has "$RIG/log" "drop :4321:4321:3003"
	door init 0 zed -c true
	want "a line with a number it can't take: passed over, said" has "$RIG/err" "the line of 'zed' is passed over: its number, '12a', is none"
	want "and no such user then: exit 1" [ "$rc" = 1 ]
	/usr/bin/sed -i "s|^sys:x:3:3::$R/home/sys:\$|sys:x:3:3::home/sys:|" "$R/etc/passwd"
	want "the rig broke sys's line" exact "$R/etc/passwd" "sys:x:3:3::home/sys:"
	: > "$RIG/log"
	door init 0 sys -c true
	want "sys's line broken: still entered, exit $rc" [ "$rc" = 0 ]
	want "sys's line broken: said" has "$RIG/err" "the line of 'sys' is passed over: its home, 'home/sys', is no full path"
	want "sys's line broken: by Android's id, its own group and inet" has "$RIG/log" "drop :3:3:3003"
	/usr/bin/rm "$R/etc/passwd" "$R/etc/group"
	door init 0 -c true
	want "no etc/passwd at all: the default user still entered, exit $rc" [ "$rc" = 0 ]
fi

# 35. A user Android knows and no line lists: entered with its own group and
# inet, its home made at its first entry, and nothing written: etc/passwd and
# etc/group stay as they were, no lock taken, nothing beside them; a second
# entry the same; a number Android has no name for is its own name; the guide
# writes nothing either.
if run_case 35; then
	/usr/bin/cp "$R/etc/passwd" "$RIG/passwd.was"
	/usr/bin/cp "$R/etc/group" "$RIG/group.was"
	same() { /usr/bin/cmp -s "$R/etc/passwd" "$RIG/passwd.was" && /usr/bin/cmp -s "$R/etc/group" "$RIG/group.was"; }
	door init 0 nobody -c true
	want "a first entry: exit 0, got $rc" [ "$rc" = 0 ]
	want "its home made" [ -d "$R/home/nobody" ]
	want "its groups: its own and inet" has "$RIG/log" "drop :9999:9999:3003"
	want "both files as they were" same
	want "no lock taken" [ "$(lines "$RIG/log" 'ln ')" = 0 ]
	want "nothing beside left" nobeside
	: > "$RIG/log"
	door init 0 nobody -c true
	want "a second entry: exit 0, got $rc" [ "$rc" = 0 ]
	want "the same groups" has "$RIG/log" "drop :9999:9999:3003"
	want "no home made again" [ "$(lines "$RIG/log" "mkdir $R/home/nobody")" = 0 ]
	want "still as they were" same
	door init 0 4321 -c true
	want "a nameless number: entered, exit $rc" [ "$rc" = 0 ]
	want "its home by the number" [ -d "$R/home/4321" ]
	want "nothing written for it" same
	: > "$RIG/log"
	door app 2000 --guide 5555
	want "the guide: exit 0, got $rc" [ "$rc" = 0 ]
	want "it shows no line of etc/passwd" hasnt "$RIG/err" "5555:x:5555"
	want "and writes nothing" same
fi

# 37. The place su keeps: --dir enters a folder as the user once its home is
# there, and only when it is the same folder by device and inode, read by
# the door in its caller's view or handed as --dir-id; else the session stays
# home and says so. A full path alone; a caller's own ENTER_DIR, the stale
# one door() hands every entry, is never read.
if run_case 37; then
	/usr/bin/mkdir -p "$RIG/somewhere"
	sid=$(/usr/bin/stat -c %d:%i "$RIG/somewhere")
	door app 0 --dir "$RIG/somewhere" bin -c true
	want "--dir: exit 0, got $rc" [ "$rc" = 0 ]
	want "the session starts there" [ "$(/usr/bin/cat "$RIG/final.pwd")" = "$RIG/somewhere" ]
	want "no name of the door's in the session" hasnt "$RIG/final.env" "ENTER_"
	# the rig's word for a folder that is another in init's view by the same path
	: > "$RIG/dir-other-view"
	door init 0 --dir "$RIG/somewhere" bin -c true
	/usr/bin/rm "$RIG/dir-other-view"
	want "another folder by the same path: still entered, exit $rc" [ "$rc" = 0 ]
	want "in its home" [ "$(/usr/bin/cat "$RIG/final.pwd")" = "$R/home/bin" ]
	want "said" has "$RIG/err" "$RIG/somewhere is another folder in this session's view than where su was typed"
	door init 0 --dir "$RIG/nowhere" bin -c true
	want "a folder that is not there: still entered, exit $rc" [ "$rc" = 0 ]
	want "in its home, too" [ "$(/usr/bin/cat "$RIG/final.pwd")" = "$R/home/bin" ]
	want "said" has "$RIG/err" "$RIG/nowhere can't be read here: the session starts in its home"
	door init 0 --dir relative/x bin -c true
	want "a relative folder: exit 1, got $rc" [ "$rc" = 1 ]
	want "said" has "$RIG/err" "--dir takes a full path"
	door init 0 --dir "$RIG/somewhere" --dir-id 1:2:3 bin -c true
	want "--dir-id, the shell door's word, none of bionicbox's: exit 1, got $rc" [ "$rc" = 1 ]
	door init 0 bin --dir
	want "--dir alone: exit 1, got $rc" [ "$rc" = 1 ]
	door init 0 bin -c true
	want "no --dir: home, whatever the caller's variables hold" [ "$(/usr/bin/cat "$RIG/final.pwd")" = "$R/home/bin" ]
	door app 2000 --guide --dir "$RIG/somewhere" bin
	want "the guide names the folder" has "$RIG/err" "the session starts in $RIG/somewhere, when bin may enter it and it is the same folder, $sid"
fi
