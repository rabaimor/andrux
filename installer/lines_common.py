# lines_common.py: lines.py's shared part: the layout's root, the words a
# template and a values file use, base-layout run from this tree, and an
# entry's form; every other part of lines.py imports it whole.


import atexit, hashlib, json, os, pathlib, re, shutil, subprocess, sys, tempfile

A = pathlib.Path(os.environ.get('ANDRUX_A') or pathlib.Path(__file__).resolve().parent.parent)
# Android's own sh, by its name on a Linux machine, or on the phone itself
MKSH = '/usr/bin/mksh' if os.path.exists('/usr/bin/mksh') else '/system/bin/sh'
LAYOUT = pathlib.Path(os.environ.get('LAYOUT') or A / 'default.layout')


def layout_root():
    # the system's root, from its layout file, as every build reads it: LAYOUT
    # in the environment, else the project's default.layout; never written here
    lp = LAYOUT
    try:
        text = lp.read_text()
    except OSError as e:
        print('phase-lines: the layout file %s can not be read: %s' % (lp, e), file=sys.stderr)
        sys.exit(2)
    roots = [l[5:] for l in text.splitlines() if l.startswith('ROOT=')]
    if len(roots) != 1 or not re.fullmatch(r'/[A-Za-z0-9._/-]*[A-Za-z0-9._-]', roots[0]) or '//' in roots[0]:
        print('phase-lines: %s: one line ROOT=, a plain full path, and it has %r' % (lp, roots), file=sys.stderr)
        sys.exit(2)
    return roots[0]


ROOT = layout_root()


def layout_value(key):
    # one folder of the layout file, under the root, as layout_root reads it
    lp = LAYOUT
    vals = [l[len(key) + 1:] for l in lp.read_text().splitlines() if l.startswith(key + '=')]
    if len(vals) != 1 or not re.fullmatch(r'[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*', vals[0]):
        die('%s: one line %s=, a plain path under the root, and it has %r' % (lp, key, vals))
    return vals[0]


# the layout's folders by the words a template names them, full paths; and the
# folders of programs, one inside the other first
FOLDERS = {'BIN': 'BINDIR', 'SBIN': 'SBINDIR', 'ETC': 'SYSCONFDIR', 'RUN': 'RUNSTATEDIR', 'TMP': 'TEMPDIR'}
FOLDERS = {w: ROOT + '/' + layout_value(k) for w, k in FOLDERS.items()}
BINS = sorted({FOLDERS['BIN'], FOLDERS['SBIN']}, key=len, reverse=True)
# tree/ as the layout has it: tree/ itself, byte for byte, by the default one
TREE = pathlib.Path(tempfile.mkdtemp(prefix='phase-lines.tree.'))
atexit.register(shutil.rmtree, TREE, ignore_errors=True)
if subprocess.run([sys.executable, '-I', '-B', str(A / 'tree-for-layout.py'), str(LAYOUT), str(TREE)]).returncode:
    sys.exit(2)
# the folder the root is made in and renamed up from: the root's own name and
# .new, in /data/local/tmp, so it keeps that folder's encryption policy
STAGE = '/data/local/tmp/%s.new' % ROOT.rsplit('/', 1)[1]
FROM = '/phase-lines-from'  # a stand-in for --from, plain as the tool wants it; turned into {SRC}
GRADES = ('measured', 'decided', 'inferred', 'rig', 'run')  # run: filled by the installer from its own place, script's alone
WORD = re.compile(r'\{([A-Z][A-Z0-9_]*)(:q)?\}')
NOTES = {}    # a part's notes for a page, None's before the first part
SHORT = []    # a page's short part, the sentences read whole
OPEN = []     # the lines that open the shell every step runs in, shown before the steps
TITLE = []    # the page's title, the template's title line
EXAMPLES = {} # a capture's text as a rig printed it, NAME -> text, for a page's preview


def die(msg):
    print('phase-lines: ' + msg, file=sys.stderr)
    sys.exit(2)


def read_values(path):
    v = {}
    for n, raw in enumerate(pathlib.Path(path).read_text().splitlines(), 1):
        l = raw.strip()
        if not l or l.startswith('#'):
            continue
        p = l.split(None, 2)
        if len(p) != 3 or p[1] not in GRADES or not re.fullmatch(r'[A-Z][A-Z0-9_]*', p[0]):
            die('%s, line %d: NAME GRADE VALUE, the grade one of %s' % (path, n, ', '.join(GRADES)))
        if p[0] in v:
            die('%s, line %d: %s a second time' % (path, n, p[0]))
        if p[0] in ('ROOT', 'STAGE'):
            die('%s, line %d: %s comes from the layout file, never a value' % (path, n, p[0]))
        v[p[0]] = (p[1], p[2])
    v['STAGE'] = ('decided', STAGE)
    return v


def tool(word, src=False):
    # base-layout as test/layout-rig.sh runs it on a Linux machine: a scratch
    # copy of the tree, its /system/bin a folder whose one program, sh, is mksh
    with tempfile.TemporaryDirectory(prefix='phase-lines.') as t:
        root = os.path.join(t, 'root')
        shutil.copytree(TREE, root, symlinks=True)
        b = os.path.join(t, 'bin')
        os.mkdir(b)
        sh = os.path.join(b, 'sh')
        pathlib.Path(sh).write_text('#!%s\nexec %s "$@"\n' % (MKSH, MKSH))
        os.chmod(sh, 0o755)
        p = pathlib.Path(root, layout_value('BINDIR'), 'base-layout')
        text = p.read_text()
        p.write_text(text.replace('/system/bin', b))
        args = [MKSH, str(p), word, '--root', ROOT] + (['--from', FROM] if src else [])
        r = subprocess.run(args, capture_output=True, text=True, env={'PATH': os.path.dirname(MKSH)})
        if r.returncode or r.stderr:
            die('base-layout %s ended with %d: %s' % (word, r.returncode, r.stderr.strip()))
        return r.stdout.splitlines()


def entry(part, do, undo=(), show=(), as_=None, capture=None, back=False):
    return {'part': part, 'do': do, 'undo': list(undo), 'show': list(show), 'as': as_,
            'capture': capture, 'back': back}
