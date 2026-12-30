#!/bin/bash
# installer-asks.sh: the installer's questions and its passwords,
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
		'backread() { return 0; }' "SRC=$RIG self=$RIG/list again=$RIG/list BB=$RIG/bb n=0 TOTAL=9 over= caps= ans= eof=0 done_u= all_u= back_cmd= back_want=" \
		'mode=${MODE:-run} undo=${UNDO:-0} renew=${RENEW-} a_USER=${A_USER-} a_GROUPS=${A_GROUPS-}'
	part install-asks.sh.in; part install-steps.sh.in
	printf '%s\n' "p '1. the list'" "t 'root' 'cat >> $RIG/log; [ -e $RIG/ok ] || { : > $RIG/ok; echo refused; exit 1; }'" \
		"q USER user 'no' 'A user?' o --user" "q GROUPS groups 'none' 'Groups?' o --group n USER 'no'" \
		"e 'case {USER} in sys) echo 3 ;; *) echo new ;; esac' c UID n USER 'no'" "e 'echo adduser {USER} >> $RIG/log' w UID 'new'" \
		"e 'echo take {USER} {UID} >> $RIG/log' u 'rm -f $RIG/taken' n UID 'new'" "e 'echo groups {GROUPS} >> $RIG/log' n GROUPS 'none'" \
		"t '{USER}' 'cat >> $RIG/log' n USER 'no'" 'say "ended, passed over:$over; undo:$(print -rn -- "$all_u" | tr "\n" "|")"'
} > "$RIG/list"
printf '%s\n' '#!/bin/sh' 'exec "$@"' > "$RIG/bb"; chmod 755 "$RIG/bb"
go() { rm -f "$RIG/log" "$RIG/ok"; : > "$RIG/log"; env "$@" /usr/bin/mksh "$RIG/list" > "$RIG/o" 2>&1; rc=$?; }

go MODE=run < /dev/null
want "no input: root alone, no step of a user's run or named" eval 'ran "" && has "{USER} is no" && hasnt "take " && has "ended"'
want "no input: the password skipped, said with how it is set later" eval 'has "no terminal to ask on; as root in andrux, passwd root sets it" && has "passed over: 1;"'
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
want "--guide: each question and condition shown, nothing run" eval 'ran "" && has "a question: A user? [no]" && has "--user answers it beforehand" && has "it runs only when {UID} is kept and is not '"'"'new'"'"'" && has "a password: <USER>'"'"'s, asked hidden and twice, given to: cat"'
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
P='alone skips it: ' A='the same again: ' U='A user? [no]: ' G='Groups? [none]: '
tty "$P=>s3 cret:x" "$A=>s3 cret:x" "$P=>s3 cret:x" "$A=>s3 cret:x" "$U=>sys" "$G=>" "$P=>other" "$A=>other"
want "a terminal: a password typed twice reaches the command whole; refused once, asked again; then the user's" eval 'ran "root:s3 cret:x|root:s3 cret:x|take sys 3|sys:other|" && has "refused" && has "it ended with 1, so nothing is set"'
want "a terminal: nothing of a password is ever shown" eval 'hasnt cret && hasnt other'
tty "$P=>one" "$A=>two" "$P=>one" "$A=>one" "$P=>one" "$A=>one" "$U=>"
want "a terminal: two that differ set nothing and are asked again" eval 'ran "root:one|root:one|" && has "the two differ; nothing is set yet"'
tty "$P=>" "$U=>"
want "a terminal: Enter alone skips the password, and takes no user" eval 'ran "" && has "skipped; as root in andrux, passwd root sets it" && has "{USER} is no"'
echo "installer-asks: $pass passed, $fail failed, $(date '+%F %T')"
[ "$fail" = 0 ]
