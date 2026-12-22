# installer-tools.py: the installer's check of its tools, installer/lines_tools.py,
# on a Linux machine: that it reads a line's commands as the shell would, passes
# the list and the runner as they are, and stops each form an older Android's
# own tools lack, put into them one at a time.
#   python3 -I -B test/installer-tools.py
import contextlib, io, pathlib, sys, tempfile
HERE = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE / 'installer'))
from lines_tools import commands, check
from lines_template import template
good = bad = 0


def want(what, ok):
    global good, bad
    if ok:
        good += 1
    else:
        bad += 1
        print('FAIL ' + what)


def names(line):
    return ' '.join(sorted(n for n, _ in commands(line)))


want('a pipe and an or', names("[ ! -x /r/busybox ] || ls -l /r | {BB} awk '$1 == \"->\" { print }' | {BB} xargs -r rm") == '[ ls {BB} {BB}')
want('what $( ) holds is a command of its own', names('[ "$(readlink /a)" = "$(readlink /b)" ] && echo init') == '[ echo readlink readlink')
want('a loop, its body and a group of one', names("for g in $(echo a | tr , ' '); do grep -q \"^$g:\" /x || printf '%s' \"$(id -g \"$g\")\" >> /x; done") == 'done echo grep id printf tr')
want('a case', names('case $(uname -m) in aarch64) echo a ;; armv7l|armv8l) echo b ;; *) uname -m ;; esac') == 'echo echo esac uname uname')
want('a word that only names a tool is no command', names("echo 'awk nsenter' mv") == 'echo')

# the list without its @ words, whose lines need a release: those are checked
# whenever an installer is made
with tempfile.NamedTemporaryFile('w', suffix='.tmpl') as t:
    t.write('\n'.join(l for l in (HERE / 'installer/install.tmpl').read_text().split('\n') if not l.startswith('@')))
    t.flush()
    out = template(t.name)
parts = ('install.sh.in', 'install-asks.sh.in', 'install-steps.sh.in', 'install-undo.sh.in', 'install-restore.sh.in')
runner = '\n'.join((HERE / 'installer' / p).read_text() for p in parts)


def said(o, r):
    # what the check says, or nothing when it passes
    err = io.StringIO()
    try:
        with contextlib.redirect_stderr(err):
            check(o, r)
    except SystemExit:
        return err.getvalue()
    return ''


def with_line(line):
    return out + [dict(out[0], do=line, undo=[])]


want('the list and the runner as they are: passed, and it says ' + said(out, runner), said(out, runner) == '')
for line, word in (("awk 1 /proc/self/mountinfo", 'awk'), ('sha256sum /x', 'sha256sum'), ('mv -n -T /a /b', 'mv'), ('echo a | xargs -r rm', 'xargs'),
                   ('/system/bin/nsenter -t 1 -m', 'nsenter'), ('readlink /a /b', 'readlink of more'), ("stat -c '%a %C' /a", "stat's %C"), ('stat -c %C /a', "stat's %C"), ('sort /a', 'sort'), ('ls $(awk 1 /x)', 'awk')):
    want('stopped in the list: ' + line, word in said(with_line(line), runner))
    if not line.startswith(('readlink', 'ls ', 'stat', '/system')):
        want('by {BB} it passes: ' + line, line.startswith(('sort', 'echo')) or said(with_line('{BB} ' + line), runner) == '')
for call in ('awk', 'nsenter', 'sha256sum', 'mv', 'head'):
    want('stopped in the runner: /system/bin/' + call, call in said(out, runner + '\n\t/system/bin/%s -x' % call))
want("stopped in the runner: stat's %C", "stat's %C" in said(out, runner + '\n\tl=$(stat -c %C "$1")'))
want('named in a comment of the runner alone: passed', said(out, runner + '\n# /system/bin/awk is none in Android 7') == '')
want('a tool looked for that nothing calls: said', 'which no step' in said([dict(e, do=e['do'].replace(' /system/bin/wc', ' /system/bin/wc /system/bin/cksum')) for e in out], runner))
print('installer-tools: %d passed, %d failed' % (good, bad))
sys.exit(1 if bad else 0)
