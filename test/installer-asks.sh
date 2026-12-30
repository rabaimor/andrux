#!/bin/bash
# installer-asks.sh: the installer's questions and its steps on the terminal,
# installer/install-asks.sh.in with install-steps.sh.in, on a Linux machine,
# never a phone: the two parts as they are, under mksh, Android's own sh, with
# a list of this rig's own whose steps write to a log. Nothing is root and
# nothing leaves /tmp; it takes about two seconds.
#   bash test/installer-asks.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd -P)
[ -x /usr/bin/mksh ] || { echo "no /usr/bin/mksh: nothing ran"; exit 2; }
RIG=$(mktemp -d /tmp/installer-asks.XXXXXX) || exit 2
trap 'rm -rf "$RIG"' EXIT
pass=0; fail=0
want() { local w=$1; shift; if "$@"; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $w"; sed 's/^/     /' "$RIG/o"; fi; }
has() { grep -qF -- "$1" "$RIG/o"; }
hasnt() { ! grep -qF -- "$1" "$RIG/o"; }
ran() { [ "$(tr '\n' '|' < "$RIG/log" 2>/dev/null)" = "$1" ]; }
part() { sed '1,/^$/d' "$here/installer/$1" | sed 's|/system/bin/sh|/usr/bin/mksh|g'; }
{
	printf '%s\n' "NL='" "'" 'put() { print -r -- "$1"; }' 'putn() { print -rn -- "$1"; }' 'say() { put "$*"; }' \
		'backread() { return 0; }' "SRC=$RIG self=$RIG/list again=$RIG/list n=0 TOTAL=9 over= caps= ans= eof=0 done_u= all_u= back_cmd= back_want=" \
		'mode=${MODE:-run} undo=${UNDO:-0} renew=${RENEW-} a_USER=${A_USER-} a_GROUPS=${A_GROUPS-}'
	part install-asks.sh.in; part install-steps.sh.in
	printf '%s\n' "p '1. the list'" "t 'echo terminal >> $RIG/log; [ -e $RIG/ok ] || { : > $RIG/ok; exit 1; }'" \
		"q USER user 'no' 'A user?' o --user" "q GROUPS groups 'none' 'Groups?' o --group n USER 'no'" \
		"e 'case {USER} in sys) echo 3 ;; *) echo new ;; esac' c UID n USER 'no'" "e 'echo adduser {USER} >> $RIG/log' w UID 'new'" \
		"e 'echo take {USER} {UID} >> $RIG/log' u 'rm -f $RIG/taken' n UID 'new'" "e 'echo groups {GROUPS} >> $RIG/log' n GROUPS 'none'" \
		"t 'echo passwd {USER} >> $RIG/log' n USER 'no'" 'say "ended, passed over:$over; undo:$(print -rn -- "$all_u" | tr "\n" "|")"'
} > "$RIG/list"
go() { rm -f "$RIG/log" "$RIG/ok"; : > "$RIG/log"; env "$@" /usr/bin/mksh "$RIG/list" > "$RIG/o" 2>&1; rc=$?; }

go MODE=run < /dev/null
want "no input: root alone, no step of a user's run or named" eval 'ran "" && has "{USER} is no" && hasnt "take " && has "ended"'
want "no input: the terminal's step passed over, said with its line" eval 'has "no terminal to ask on; run it when you want: echo terminal" && has "passed over: 1;"'
printf 'sys\n\n' > "$RIG/in"; go MODE=run < "$RIG/in"
want "sys, then the default: taken by its number, no adduser, no groups, no shell asked" eval 'ran "take sys 3|" && hasnt shell'
want "the step for a new name said as passed over" has "passed over, since {UID} is '3', not 'new'"
printf 'bob\nmedia_rw,audio\n' > "$RIG/in"; go MODE=run < "$RIG/in"
want "a new name: adduser, no take; two groups" ran "adduser bob|groups media_rw,audio|"
printf 'Bad\nroot\na b\nx:y\nsys\na,,b\nnone\n' > "$RIG/in"; go MODE=run < "$RIG/in"
want "answers of no use asked again, each said why" eval 'ran "take sys 3|" && has "a letter first" && has "root is on the phone already" && has "one comma between them"'
go MODE=run A_USER=sys A_GROUPS=media_rw < /dev/null
want "answered beforehand: nothing asked" eval 'ran "take sys 3|groups media_rw|" && hasnt "[?]"'
go MODE=run A_USER=Bad < /dev/null
want "a wrong answer beforehand stops it before any step of a user's" eval '[ $rc = 1 ] && ran "" && has "--user Bad is no answer to: A user?"'
go MODE=run RENEW=restore A_USER= < "$RIG/in"
want "--restore asks nothing: its users come back with their data" eval 'ran "" && hasnt "[?]" && has "the users'"'"' own come back"'
go MODE=guide < /dev/null
want "--guide: each question and condition shown, nothing run" eval 'ran "" && has "a question: A user? [no]" && has "--user answers it beforehand" && has "it runs only when {UID} is kept and is not '"'"'new'"'"'" && has "on the terminal itself: echo passwd <USER>"'
go UNDO=1 < /dev/null
want "--undo: nothing asked, the undo lines read" eval 'ran "" && hasnt "[?]" && has "undo:rm -f $RIG/taken|-|"'
# on a real terminal: python's pty hands each answer once its prompt shows
cat > "$RIG/pty.py" <<'PY'
import os, pty, sys, time
rig, answers = sys.argv[1], [a.split('=>', 1) for a in sys.argv[2:]]
pid, fd = pty.fork()
if pid == 0:
    os.execv('/usr/bin/mksh', ['mksh', rig + '/list'])
out = b''
def read():
    global out
    try:
        d = os.read(fd, 4096)
    except OSError:
        return False
    out += d
    return bool(d)
seen = 0
for prompt, a in answers:
    while prompt.encode() not in out[seen:]:
        if not read():
            break
    seen = out.rfind(prompt.encode()) + len(prompt)
    os.write(fd, a.encode() + b'\n')
while read():
    pass
os.waitpid(pid, 0)
sys.stdout.buffer.write(out.replace(b'\r', b''))
PY
tty() { rm -f "$RIG/log" "$RIG/ok"; : > "$RIG/log"; timeout 20 python3 -I "$RIG/pty.py" "$RIG" "$@" > "$RIG/o" 2>&1; }
P='leaves it for later: '
tty "$P=>" 'A user? [no]: =>sys' 'Groups? [none]: =>'
want "a terminal: a step runs with no question before it; ended by 1, Enter runs it again; the user's password last" eval 'ran "terminal|terminal|take sys 3|passwd sys|" && has "it ended with 1" && has "passed over: 5;"'
tty "$P=>my password" "$P=>" 'A user? [no]: =>'
want "a terminal: a word that is no answer, as a password typed there, passes nothing over" eval 'ran "terminal|terminal|" && hasnt "[*] passed over"'
tty "$P=>s" 'A user? [no]: =>'
want "a terminal: s leaves the password for later, Enter takes no user" eval 'ran "terminal|" && has "passed over; run it when you want" && has "{USER} is no"'
echo "installer-asks: $pass passed, $fail failed, $(date '+%F %T')"
[ "$fail" = 0 ]
