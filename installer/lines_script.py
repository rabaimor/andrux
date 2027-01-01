# lines_script.py: lines.py's script mode: the installer, its runner with
# the list put in, one call a line: e an entry, q a question, t a
# password, p a part, k the way back's read.
from lines_common import *
from lines_steps import PKGS
from lines_tools import check

UNDO_FORMS = (re.compile(r'rmdir (/\S+)'), re.compile(r'rm (/\S+)'), re.compile(r'rm -f (/\S+)'),
              re.compile(r'rm -rf (/\S+|\{WORK\})'),
              re.compile(r'\{BB\} mv -n -T (/\S+) (/\S+)'), re.compile(r'\[ ! -d (/\S+) \] \|\| rmdir \1'),
              re.compile(r'\[ ! -x (/\S+/apk) \] \|\| \1 --repositories-file /dev/null --quiet del \$\(sed "s/\[@<>=~\]\.\*//" /\S+/apk/world\)'),
              re.compile(r'\[ ! -d (/\S+) \] \|\| ls -l \1 \| \{BB\} awk \'\$\(NF - 1\) == "->" && \(\$NF == "(/\S+/busybox)" \|\| \$NF == "\2\.suid"\) \{ print "\1/" \$\(NF - 2\) \}\' \| \{BB\} xargs -r rm'))


def sq(s):
    # one word for sh, in single quotes, a quote inside as '\''
    return "'" + s.replace("'", "'\\''") + "'"


def runner_text(runner):
    # the runner whole: each line #@part NAME put in as the file NAME beside
    # it, that file's head, its comment lines to the first empty one, left
    # out, so the installer reads as the one file the runner was before
    here = pathlib.Path(runner).parent
    out = []
    for l in pathlib.Path(runner).read_bytes().decode('utf-8').split('\n'):
        if not l.startswith('#@part'):
            out.append(l)
            continue
        name = l[len('#@part '):]
        if not re.fullmatch(r'[a-z][a-z0-9.-]*\.sh\.in', name):
            die('%s: #@part takes a file beside it, as install-steps.sh.in, and has %r' % (runner, l))
        part = (here / name).read_bytes().decode('utf-8').split('\n')
        if part[-1] == '':
            part.pop()
        k = 0
        while k < len(part) and part[k].startswith('#'):
            k += 1
        if k == 0 or k == len(part) or part[k] != '':
            die('%s: no head, comment lines then an empty one, at its top' % name)
        if any(x.startswith('#@') for x in part[k + 1:]):
            die('%s: a mark of the runner\'s, #@, belongs to install.sh.in alone' % name)
        out += part[k + 1:]
    return '\n'.join(out)


def script(out, tmpl, values_path, runner):
    # the installer: RUNNER, rig/install.sh.in or wherever it lives, with the
    # list put in at its line #@list, one call a line: k a read of the way
    # back, p a part, e an entry; each word in braces left for the runner,
    # {SRC} and {BB} from its own place, a capture's from what its entry printed.
    # AGENTS.md: a source file past 300 lines fails the build, so the tree's
    # size check runs first, its words on stderr, never into the installer
    if subprocess.run(['sh', str(A / 'test/size-check.sh')], stdout=sys.stderr).returncode:
        die('a source file past 300 lines: no installer made')
    raw = runner_text(runner)
    # Android 7 to 9 have fewer tools: every line held against them
    check(out, raw)
    # the root and its folders, the layout file's, wherever the runner names them
    text = raw.replace('@ROOT@', ROOT).replace('@BINS@', '|'.join('*' + d[len(ROOT):] for d in BINS))
    text = re.sub('@([A-Z]+DIR)@', lambda m: layout_value(m.group(1)), text)
    # the words the runner fills itself, its values file's
    own = {w for w, (grade, _) in read_values(values_path).items() if grade == 'run'}
    for mark in ('#@made', '#@list', '#@total', '#@base'):
        if text.count(mark) != 1 and not (mark == '#@base' and mark not in text):
            die('%s: the line %s once, and it has it %d times' % (runner, mark, text.count(mark)))
    lines, part, total, caps = [], None, 0, set()
    for e in out:
        if e.get('slot') or e.get('stop'):
            die('the installer runs alone: no slot and no stop, and the list has %r' % (e.get('slot') or e.get('stop')))
        if e['as'] is not None:
            die('the installer runs every step as root: no as, and %r has one' % e['do'])
        for s in [e['do']] + e['undo'] + e['show'] + ([e['fails']] if e.get('fails') else []):
            if '\n' in s:
                die('a line of the list holds a line break: %r' % s)
            for m in WORD.finditer(s if not e.get('ask') else e['ask']['default'] + e['ask']['text']):
                if m.group(2):
                    die('{%s:q} has no place in the installer' % m.group(1))
                if m.group(1) not in own and m.group(1) not in caps:
                    die('{%s} in %r: neither a word the installer fills itself nor an earlier capture' % (m.group(1), s))
        for u in e['undo']:
            if not any(f.fullmatch(u) for f in UNDO_FORMS):
                die('an undo the installer\'s --undo can\'t guard by the phone\'s state: %r' % u)
        if e['capture']:
            caps.add(e['capture'])
        if e.get('ask'):
            caps.add(e['ask']['name'])
    for e in out:
        if e['back']:
            lines.append(' '.join(['k', sq(e['do'])] + [x for s in e['show'] for x in ('s', sq(s))]))
    for e in out:
        if e['back']:
            continue
        if e['part'] != part:
            part = e['part']
            lines.append('p ' + sq(part))
        cond = ['w', e['when'][0], sq(e['when'][1])] if e.get('when') else ['n', e['unless'][0], sq(e['unless'][1])] if e.get('unless') else []
        if e.get('ask'):
            a = e['ask']
            lines.append(' '.join(['q', a['name'], a['kind'], sq(a['default']), sq(a['text'])] + (['o', a['option']] if a['option'] else []) + cond))
            total += 1
            continue
        if e.get('password'):
            if e['undo'] or e['show'] or e['capture']:
                die('a password\'s step shows nothing to check and has no undo of its own: %r' % e['do'])
            lines.append(' '.join(['t', sq(e['password']), sq(e['do'])] + cond))
            total += 1
            continue
        w = ['e', sq(e['do'])]
        for u in e['undo']:
            w += ['u', sq(u)]
        for s in e['show']:
            w += ['s', sq(s)]
        if e['capture']:
            w += ['c', e['capture']]
        if e.get('fails'):
            w += ['f', sq(e['fails'])]
        if e.get('partial'):
            w.append('x')
        lines.append(' '.join(w + cond))
        total += 1
    lines.append('end')
    # the runner's sum is of the runner whole, its parts put in
    made = '# made by installer/lines.py script from %s, sha256 %s, and its runner %s, sha256 %s' % (
        os.path.basename(tmpl), hashlib.sha256(pathlib.Path(tmpl).read_bytes()).hexdigest()[:16],
        os.path.basename(runner), hashlib.sha256(raw.encode('utf-8')).hexdigest()[:16])
    text = text.replace('#@made', made).replace('#@total', 'TOTAL=%d' % total).replace('#@list', '\n'.join(lines))
    text = text.replace('#@base', "BASE='%s'" % ' '.join(PKGS))
    sys.stdout.write(text)
