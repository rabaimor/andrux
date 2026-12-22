# lines_tools.py: lines.py's check of the tools: every command of the list and
# of its runner is one Android 7 to 16 all have and take the same way, or the
# release's busybox, {BB}, or a program of the root. An older Android's own
# say no word when a form is new to them, so the list is stopped here, when
# it is made, not on somebody's phone.
from lines_common import *

# what Android 7 to 9 have not, or take otherwise (measured 2026-12-22 on
# Google's own images): nsenter none; awk none in 7 and 8; sha256sum none in
# 7; mv no -T, and in 7 an -n that overwrites; xargs -r runs its command on
# nothing; readlink one name alone; stat's %C answers ? on 7 to 9
NEVER = {'awk': 'none in Android 7 and 8', 'nsenter': 'none in Android 7 to 9', 'unshare': 'none in Android 7 to 9',
         'sha256sum': 'none in Android 7', 'mv': 'no -T in Android 7 to 9, and in 7 an -n that overwrites',
         'xargs': 'in Android 7 to 9 -r runs its command on nothing'}
# the shell's own words, mksh's
SHELL = set('[ ! : echo exit test true false cd case esac for do done if then else fi while in read print set'.split())
CHECK = re.compile(r'do    ls -1((?: /system/bin/[a-z0-9_]+)+)')


def closing(s, i):
    # where the $( whose inside begins at i ends, quotes and nested ones read
    depth, q = 1, ''
    while i < len(s):
        c = s[i]
        if q:
            q = '' if c == q else q
        elif c in '\'"':
            q = c
        elif c in '()':
            depth += 1 if c == '(' else -1
            if not depth:
                return i
        i += 1
    die('a $( with no end in the list: %r' % s)


def commands(line):
    # every simple command in a line, its first word and the others; what
    # $( ) holds is read as commands of its own, and it, like whatever stands
    # in quotes, is the one word Q outside
    out, s, i, dq = [], '', 0, False
    while i < len(line):
        c = line[i]
        if line.startswith('$(', i):
            j = closing(line, i + 2)
            out += commands(line[i + 2:j])
            s, i = s + 'Q', j
        elif c == "'" and not dq:
            s, i = s + 'Q', line.index("'", i + 1)
        elif c == '"':
            s, dq = s + ('' if dq else 'Q'), not dq
        elif not dq:
            s += c
        i += 1
    s = re.sub(r'\bfor \w+ in [^;]*;|\bcase \S+ in |[a-z0-9_|*]+\) (?=[a-z\[])', ' ; ', s)
    for c in re.split(r'\|\||&&|[|;()]|\bdo\b|\bthen\b|\belse\b', s):
        w = [x for x in c.split() if not re.match(r'[0-9]*[<>]', x) and x not in '{}']
        while w and re.fullmatch(r'!|[A-Za-z_]\w*=\S*', w[0]):
            w.pop(0)
        if w:
            out.append((w[0], w[1:]))
    return out


def no_label_by_stat(text):
    m = re.search(r"stat -c ('[^']*%C|\S*%C).*", text)
    if m:
        die("stat's %%C, in %r: Android 7 to 9's answers ? to it, so by ls -1Zd" % m.group(0)[:100])


def check_line(line, have):
    no_label_by_stat(line)
    for name, rest in commands(line):
        if name in SHELL or name.startswith(('{', '$', 'Q')):
            continue
        if name.startswith(ROOT + '/'):
            continue
        base = name[len('/system/bin/'):] if name.startswith('/system/bin/') else name
        if base in NEVER:
            die('%s, in %r: %s, so by {BB}' % (base, line, NEVER[base]))
        if base not in have:
            die('%s, in %r: not among the tools the list looks for first' % (base, line))
        if base == 'readlink' and len([r for r in rest if not r.startswith('-')]) > 1:
            die('readlink of more than one name, in %r: Android 7 to 9 take one' % line)


def check(out, runner):
    # the list's lines, then each program of /system/bin the runner names
    look = [set(p[len('/system/bin/'):] for p in m.group(1).split()) for e in out if not e.get('ask') for m in [CHECK.fullmatch('do    ' + e['do'])] if m]
    if len(look) != 1:
        die('one entry of the list looks for the tools in /system/bin, by ls -1, and it has %d' % len(look))
    have = look[0]
    for bad in sorted(have & set(NEVER)):
        die('the list looks for %s, which is %s' % (bad, NEVER[bad]))
    for e in out:
        if not e.get('ask'):
            for l in [e['do']] + e['undo']:
                check_line(l, have)
    code = '\n'.join(l for l in runner.split('\n') if not l.lstrip().startswith('#'))
    no_label_by_stat(code)
    for name in sorted(set(re.findall(r'/system/bin/([a-z0-9_]+)', code))):
        if name in NEVER:
            die('the runner calls /system/bin/%s, %s, so by "$BB"' % (name, NEVER[name]))
        if name not in have:
            die('the runner calls /system/bin/%s, not among the tools the list looks for first' % name)
    used = set(n[len('/system/bin/'):] if n.startswith('/system/bin/') else n for e in out if not e.get('ask') for l in [e['do']] + e['undo'] for n, _ in commands(l))
    text = code + '\n'
    for name in sorted(have - used):
        if not re.search(r'(?<![\w/-])(/system/bin/)?%s (?=[-"$/A-Za-z0-9<%%])' % re.escape(name), text):
            die('the list looks for %s, which no step and no line of the runner calls' % name)
