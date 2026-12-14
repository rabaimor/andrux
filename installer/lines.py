# lines.py: a list of single root commands for one phone, made from a
# template and that phone's values: installer/install.tmpl, whose head says
# the format, and a values file, installer/install.values for the installer.
# The base's part is andrux-layout's own lines, run here from this tree, so
# the list can't drift from the table, tree/usr/lib/andrux/layout.
#
#   python3 -I -B installer/lines.py script TEMPLATE VALUES RUNNER > install
#       the installer: RUNNER, installer/install.sh.in, with the list in it,
#       each word in braces left for it to fill when it runs
#   python3 -I -B installer/lines.py phone TEMPLATE VALUES [--draft]
#       the list as it goes to that phone: each entry, what it must print and
#       its undoing; then the way back. Refused while a word it uses is only
#       inferred or has no value; --draft prints it all the same, each such
#       word marked «NAME=value?».
#   python3 -I -B installer/lines.py json TEMPLATE VALUES
#       the same entries for a test rig, one JSON object a line
#   python3 -I -B installer/lines.py page TEMPLATE VALUES [--example NAME=FILE]... [--check PAGE]
#       a page for that phone, in Markdown: the template's title and notes,
#       then every step with what it must show and its undo, then the way
#       back; a word still inferred, or a capture's, written <NAME>, a
#       placeholder; --example shows FILE below the step that keeps NAME,
#       what a rig's step printed; --check compares PAGE with it and says
#       the first line that differs
#
# Checked before anything is printed: every line andrux-layout prints for
# the base has a form whose undoing is known here, and those undoings, read
# backwards, are exactly andrux-layout's own undo. A capture's word is left
# in braces: the installer or a rig fills it from what the entry printed.
# It runs on a Linux machine with mksh, Android's own sh, at /usr/bin/mksh.
import hashlib, json, os, pathlib, re, shutil, subprocess, sys, tempfile

A = pathlib.Path(os.environ.get('ANDRUX_A') or pathlib.Path(__file__).resolve().parent.parent)
MKSH = '/usr/bin/mksh'
def layout_root():
    # the system's root, from its layout file, as every build reads it: LAYOUT
    # in the environment, else the project's default.layout; never written here
    lp = pathlib.Path(os.environ.get('LAYOUT') or A / 'default.layout')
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
    # andrux-layout as test/layout-rig.sh runs it on a Linux machine: a scratch
    # copy of A's tree, its /system/bin a folder whose one program, sh, is mksh
    with tempfile.TemporaryDirectory(prefix='phase-lines.') as t:
        root = os.path.join(t, 'root')
        shutil.copytree(A / 'tree', root, symlinks=True)
        b = os.path.join(t, 'bin')
        os.mkdir(b)
        sh = os.path.join(b, 'sh')
        pathlib.Path(sh).write_text('#!/bin/sh\nexec %s "$@"\n' % MKSH)
        os.chmod(sh, 0o755)
        p = pathlib.Path(root, 'usr/sbin/andrux-layout')
        text = p.read_text()
        p.write_text(text.replace('/system/bin', b))
        args = [MKSH, str(p), word, '--root', ROOT] + (['--from', FROM] if src else [])
        r = subprocess.run(args, capture_output=True, text=True, env={'PATH': '/usr/bin'})
        if r.returncode or r.stderr:
            die('andrux-layout %s ended with %d: %s' % (word, r.returncode, r.stderr.strip()))
        return r.stdout.splitlines()


def entry(part, do, undo=(), show=(), as_=None, capture=None, back=False):
    return {'part': part, 'do': do, 'undo': list(undo), 'show': list(show), 'as': as_,
            'capture': capture, 'back': back}


def copies():
    # the files andrux-layout lines copies in, by their place under the root
    out = []
    for l in tool('lines', src=True):
        w = l.split()
        if w[0] == 'cp' and len(w) == 3 and w[1].startswith(FROM + '/'):
            out.append(w[1][len(FROM) + 1:])
    return out


def srcsums(part):
    # the sources' sums before anything is written: a sync that is behind stops the list at its start
    rels = copies()
    sums = ['%s  {SRC}/%s' % (hashlib.sha256((A / 'tree' / r).read_bytes()).hexdigest(), r) for r in rels]
    return dict(entry(part, 'sha256sum ' + ' '.join('{SRC}/' + r for r in rels), show=sums),
                fails='a file of the release is not the one this list was made from: push the release again, whole')


USERS = re.compile(r'\[ -e (\S+) \] \|\| \[ -L \1 \] \|\| \S+/usr/sbin/andrux-layout (passwd|group) > \1\.new')
USERS_PUT = re.compile(r'\[ ! -s (\S+)\.new \] \|\| mv -n \1\.new \1')


def base(part):
    lines = tool('lines', src=True)
    if not lines or lines[0] != 'mkdir ' + ROOT:
        die('andrux-layout lines no longer begins with mkdir %s' % ROOT)
    for l, w in zip(lines[1:4], ('chown', 'chmod', 'chcon')):
        if l.split()[0] != w or not l.endswith(' ' + ROOT):
            die('andrux-layout lines: the root\'s %s is no longer its line %d: %s' % (w, lines.index(l) + 1, l))
    out = [entry(part, 'mkdir {STAGE}', ['rmdir {STAGE}'])]
    out += [entry(part, l[:-len(ROOT)] + '{STAGE}') for l in lines[1:4]]
    out.append(entry(part, "stat -c '%d %i' {STAGE}", capture='STAGE_INODE'))
    out.append(entry(part, 'mv -n -T {STAGE} ' + ROOT, ['mv -n -T %s {STAGE}' % ROOT]))
    out.append(entry(part, "stat -c '%d %i' " + ROOT, show=['{STAGE_INODE}']))
    copied, summed, i = [], False, 4
    while i < len(lines):
        l = lines[i]
        m = USERS.fullmatch(l)
        if m:
            path, kind = m.group(1), m.group(2)
            n = USERS_PUT.fullmatch(lines[i + 1]) if i + 1 < len(lines) else None
            if not n or n.group(1) != path:
                die('andrux-layout lines: the line after %s is not its put: %s' % (path, lines[i + 1:i + 2]))
            if not summed:
                if not copied:
                    die('andrux-layout lines: no file copied before the users\' files')
                sums = []
                for c in copied:
                    data = (A / 'tree' / c[len(ROOT) + 1:]).read_bytes()
                    sums.append('%s  %s' % (hashlib.sha256(data).hexdigest(), c))
                out.append(entry(part, 'sha256sum ' + ' '.join(copied), show=sums))
                summed = True
            # the tool's own two lines, run as root once the sums above have read
            # every copy, the tool among them: the first can fail after its
            # redirect has made the .new file, so it takes that back in any case
            out.append(dict(entry(part, l, ['rm -f %s.new' % path]), partial=True))
            out.append(entry(part, lines[i + 1], ['rm ' + path]))
            i += 2
            continue
        w = l.split()
        if w[0] == 'mkdir' and len(w) == 2:
            out.append(entry(part, l, ['rmdir ' + w[1]]))
        elif w[:2] == ['ln', '-sn'] and len(w) == 4:
            out.append(entry(part, l, ['rm ' + w[3]]))
        elif w[0] == 'cp' and len(w) == 3 and w[1].startswith(FROM + '/'):
            if summed:
                die('andrux-layout lines: a file copied after the users\' files: ' + l)
            out.append(entry(part, 'cp {SRC}%s %s' % (w[1][len(FROM):], w[2]), ['rm ' + w[2]]))
            copied.append(w[2])
        elif w[0] in ('chown', 'chmod', 'chcon'):
            out.append(entry(part, l))
        else:
            die('a line of andrux-layout lines whose undoing is not known here: ' + l)
        i += 1
    if not summed:
        die('andrux-layout lines: no users\' files at its end')
    # the undoings backwards; the stage's two stand for the tool's one rmdir of the root
    got = []
    for e in reversed(out):
        for u in e['undo']:
            if u == 'mv -n -T %s {STAGE}' % ROOT or re.fullmatch(r'rm -f \S+\.new', u):
                continue
            got.append('rmdir ' + ROOT if u == 'rmdir {STAGE}' else u)
    want = tool('undo')
    if got != want:
        for k, (g, w) in enumerate(zip(got + [''] * len(want), want + [''] * len(got))):
            if g != w:
                die('the undoings backwards differ from andrux-layout undo at line %d: %r, the tool %r' % (k + 1, g, w))
    return out


def root(part):
    # the empty root: made in {STAGE}, given its owner, mode and label, renamed
    # up, so it keeps that folder's encryption policy; the packages fill it
    lines = tool('lines', src=True)
    if not lines or lines[0] != 'mkdir ' + ROOT:
        die('andrux-layout lines no longer begins with mkdir %s' % ROOT)
    for l, w in zip(lines[1:4], ('chown', 'chmod', 'chcon')):
        if l.split()[0] != w or not l.endswith(' ' + ROOT):
            die('andrux-layout lines: the root\'s %s is no longer its line %d: %s' % (w, lines.index(l) + 1, l))
    out = [entry(part, 'mkdir {STAGE}', ['rmdir {STAGE}'])]
    out += [entry(part, l[:-len(ROOT)] + '{STAGE}') for l in lines[1:4]]
    out.append(entry(part, "stat -c '%d %i' {STAGE}", capture='STAGE_INODE'))
    out.append(entry(part, 'mv -n -T {STAGE} ' + ROOT, ['mv -n -T %s {STAGE}' % ROOT]))
    out.append(entry(part, "stat -c '%d %i' " + ROOT, show=['{STAGE_INODE}']))
    return out


def tablepass(part):
    # every path of the table given its owner, mode and label once the
    # packages have made it, by andrux-layout's own lines less the root's; the
    # packages' removal takes each away, so no undo of its own
    lines = tool('lines', src=True)
    out = []
    for l in lines[4:]:
        w = l.split()
        if w[0] in ('chown', 'chmod', 'chcon'):
            out.append(entry(part, l))
    if not out:
        die('andrux-layout lines: no owner, mode or label lines after the root\'s')
    return out


# the base's packages, in the order pacman -U takes them and -R the other way
PKGS = ('filesystem', 'andrux', 'openssh', 'pacman', 'busybox')

def release():
    # the release folder: one folder a processor, each pacman, bootstrap.conf
    # and the base's packages, one file a name: RELEASE in the environment
    r = os.environ.get('RELEASE')
    if not r or not os.path.isdir(r):
        die('RELEASE, the release folder with a folder a processor, is not given or not there')
    arches = sorted(d for d in os.listdir(r) if os.path.isdir(os.path.join(r, d)))
    if not arches:
        die('%s holds no folder a processor' % r)
    out = {}
    for a in arches:
        files = ['pacman', 'bootstrap.conf']
        vers = {}
        for p in PKGS:
            m = [x for x in os.listdir(os.path.join(r, a))
                 if re.fullmatch(re.escape(p) + r'-([0-9][^/]*)-' + re.escape(a) + r'\.pkg\.tar\.zst', x)]
            if len(m) != 1:
                die('%s/%s: %d files of the package %s, and one is wanted' % (r, a, len(m), p))
            files.append(m[0])
            vers[p] = m[0][len(p) + 1:-len('-%s.pkg.tar.zst' % a)]
        out[a] = (files, vers)
    v0 = list(out.values())[0][1]
    for a, (files, vers) in out.items():
        if vers != v0:
            die('the packages\' versions differ between processors: %s %r, %r' % (a, vers, v0))
    return r, out, v0


def relsums(part):
    # each processor's release files summed before anything is written, the
    # phone's own alone run, by the capture ARCH
    r, arches, _ = release()
    out = []
    for a, (files, _) in arches.items():
        sums = ['%s  {SRC}/%s/%s' % (hashlib.sha256(pathlib.Path(r, a, f).read_bytes()).hexdigest(), a, f) for f in files]
        out.append(dict(entry(part, 'sha256sum ' + ' '.join('{SRC}/%s/%s' % (a, f) for f in files), show=sums),
                        when=['ARCH', a],
                        fails='a file of the release is not the one this list was made from: push the release again, whole'))
    return out


def bootstrap(part):
    # the base's packages put in by the release's own pacman with its
    # bootstrap.conf, copied into the tree first, so the way back's pacman, the
    # installed one, finds it at an absolute path: pacman's own output is
    # dropped, its warnings and errors are not; the way back removes all four
    # and every package installed since, in one transaction, so none is left
    # depending on another, while pacman itself is there, its -n taking a config
    # file changed by hand with the rest, since the runner refuses a plain
    # --undo while one is, and a --renew keeps a copy first
    _, _, vers = release()
    conf = ROOT + '/var/lib/pacman/bootstrap.conf'
    pk = ' '.join('{SRC}/{ARCH}/%s-%s-{ARCH}.pkg.tar.zst' % (p, vers[p]) for p in PKGS)
    undo = '[ ! -x %s/usr/bin/pacman ] || %s/usr/bin/pacman --config %s -Rn --noconfirm $(%s/usr/bin/pacman --config %s -Qq) > /dev/null' % (
        ROOT, ROOT, conf, ROOT, conf)
    return [dict(entry(part, '{SRC}/{ARCH}/pacman --config %s -U --noconfirm %s > /dev/null' % (conf, pk), [undo]),
                 partial=True,
                 fails='pacman did not put the base in: what it showed above says why')]


def table():
    # A's table, usr/lib/andrux/layout: path -> (kind, owner, group, mode, label)
    words, rows = {}, {}
    for raw in (A / 'tree/usr/lib/andrux/layout').read_text().splitlines():
        l = raw.split('#', 1)[0].split()
        if not l:
            continue
        if l[0] == '=':
            words[l[1]] = l[2]
            continue
        path, kind, o, g, m, lab = l[:6]
        rows[path] = (kind, words.get(o, o), words.get(g, g), m, words.get(lab, lab))
    return rows


def fix(part, path, uid, k):
    # a path that arrived by rename given the table's owner, mode and label;
    # each first read, so its undoing puts back what was there
    rel = path[len(ROOT) + 1:] if path.startswith(ROOT + '/') else None
    rows = table()
    key = rel if rel in rows else ('home/*' if rel and rel.startswith('home/') and '/' not in rel[5:] else None)
    if key is None:
        die('@fix %s: no line of the table for it' % path)
    kind, o, g, m, lab = rows[key]
    if kind != 'd':
        die('@fix %s: only a folder here, and the table has %s' % (path, kind))
    if (o, g) == ('user', 'user'):
        if uid is None:
            die('@fix %s: a home takes its user\'s number after it' % path)
        o = g = uid
    elif uid is not None:
        die('@fix %s: a number only for a home' % path)
    return [entry(part, 'stat -c %%u:%%g %s' % path, capture='OWN%d' % k),
            entry(part, 'stat -c %%a %s' % path, capture='MODE%d' % k),
            entry(part, 'stat -c %%C %s' % path, capture='LAB%d' % k),
            entry(part, 'chown %s:%s %s' % (o, g, path), ['chown {OWN%d} %s' % (k, path)]),
            entry(part, 'chmod %s %s' % (m, path), ['chmod {MODE%d} %s' % (k, path)]),
            entry(part, 'chcon %s %s' % (lab, path), ['chcon {LAB%d} %s' % (k, path)])]


def read(part):
    # each line andrux-layout read prints, with as many of expect's lines as
    # it names paths: a stat line for the paths but the links, then for the
    # links a stat line without the label, a line of ls -Z for each one's own
    # label, and readlink
    r, x = tool('read'), tool('expect')
    if not r or not r[0].startswith("stat -c '"):
        die('andrux-layout read no longer begins with its stat line')
    out, k = [], 0
    for line in r:
        n = sum(1 for w in line.replace(';', ' ').split() if w.startswith('/'))
        out.append(entry(part, line, show=x[k:k + n]))
        k += n
    if k != len(x):
        die('andrux-layout expect prints %d lines for %d names' % (len(x), k))
    return out


def template(path):
    out, part, cur = [], None, None
    for n, raw in enumerate(pathlib.Path(path).read_text().splitlines(), 1):
        if not raw.strip() or raw.lstrip().startswith('#'):
            continue
        # the root, the layout file's, wherever the list names it
        raw = raw.replace('{ROOT}', ROOT)
        key, _, rest = raw.partition(' ')
        rest = rest.strip()
        if key == 'title':
            if TITLE or part is not None or not rest:
                die('%s, line %d: one title, before the first part' % (path, n))
            TITLE.append(rest)
        elif key == 'note':
            if not rest:
                die('%s, line %d: a note without its text' % (path, n))
            NOTES.setdefault(part, []).append(rest)
        elif key == 'short':
            if not rest or part is not None:
                die('%s, line %d: short, with its text, before the first part' % (path, n))
            SHORT.append(rest)
        elif key == 'open':
            if not rest or part is not None:
                die('%s, line %d: open, with its command, before the first part' % (path, n))
            OPEN.append(rest)
        elif key == 'when':
            w = rest.split(None, 1)
            if cur is None or len(w) != 2 or cur.get('when') or not re.fullmatch(r'[A-Z][A-Z0-9_]*', w[0]):
                die('%s, line %d: when NAME TEXT, once, after an entry' % (path, n))
            if not any(e['capture'] == w[0] for e in out):
                die('%s, line %d: when %s: no earlier entry keeps that word' % (path, n, w[0]))
            cur['when'] = w
        elif key == 'fails':
            if cur is None or not rest or cur.get('fails'):
                die('%s, line %d: fails, with its text, once, after an entry' % (path, n))
            cur['fails'] = rest
        elif key == 'partial':
            if cur is None or rest:
                die('%s, line %d: partial, alone, after an entry' % (path, n))
            cur['partial'] = True
        elif key == '==':
            part, cur = rest, None
        elif key in ('do', 'back'):
            if not rest:
                die('%s, line %d: %s without a command' % (path, n, key))
            cur = entry(part, rest, back=key == 'back')
            out.append(cur)
        elif key in ('undo', 'show', 'as', 'capture'):
            if cur is None:
                die('%s, line %d: %s before any entry of its part' % (path, n, key))
            if not rest:
                die('%s, line %d: %s without its text' % (path, n, key))
            if key in ('undo', 'show'):
                cur[key].append(rest)
            elif cur['as' if key == 'as' else 'capture'] is not None:
                die('%s, line %d: a second %s' % (path, n, key))
            elif key == 'capture' and not re.fullmatch(r'[A-Z][A-Z0-9_]*', rest):
                die('%s, line %d: a capture is named in capitals' % (path, n))
            else:
                cur['as' if key == 'as' else 'capture'] = rest
        elif key == '@layout':
            out += base(part)
            cur = None
        elif key == '@root':
            out += root(part)
            cur = None
        elif key == '@tablepass':
            out += tablepass(part)
            cur = None
        elif key == '@relsums':
            out += relsums(part)
            cur = None
        elif key == '@bootstrap':
            out += bootstrap(part)
            cur = None
        elif key == '@read':
            out += read(part)
            cur = None
        elif key == '@srcsums':
            out.append(srcsums(part))
            cur = None
        elif key == '@fix':
            w = rest.split()
            if len(w) not in (1, 2) or not w[0].startswith('/'):
                die('%s, line %d: @fix PATH [UID]' % (path, n))
            nfix = sum(1 for e in out if e.get("fixed")) // 6 + 1
            for e in fix(part, w[0], w[1] if len(w) == 2 else None, nfix):
                out.append(dict(e, fixed=True))
            cur = None
        elif key == '@rename':
            w = rest.split()
            if len(w) != 2:
                die('%s, line %d: @rename SRC DST' % (path, n))
            out.append(dict(entry(part, ''), rename=w))
            cur = None
        elif key == '@slot':
            if not rest:
                die('%s, line %d: @slot without what it waits on' % (path, n))
            out.append(dict(entry(part, ''), slot=rest))
            cur = None
        elif key == '@stop':
            if not rest:
                die('%s, line %d: @stop without what it waits for' % (path, n))
            out.append(dict(entry(part, ''), stop=rest))
            cur = None
        else:
            die('%s, line %d: no word %r in a template' % (path, n, key))
    if not any(e['back'] for e in out):
        die('%s: no back line, so its way back is never checked' % path)
    return out


def renames(out, raw):
    # @rename SRC DST: the plan's try first, an empty folder made beside SRC and
    # renamed beside DST, its inode compared, since a rename the kernel refuses
    # becomes a copy in mv; then the rename itself, its inode compared too
    res, k = [], 0
    for e in out:
        if not e.get('rename'):
            res.append(e)
            continue
        k += 1
        src, dst = e['rename']
        for x in (src, dst):
            r = raw(x)
            if not r.startswith('/') or r.endswith('/') or '«' in r:
                die('@rename takes two full paths with known values, and %r is none' % x)
        # the words stay in braces, filled and marked with every other; a bare
        # word's folder is its value's
        def parent(x):
            if WORD.fullmatch(x):
                return raw(x).rsplit('/', 1)[0] or '/'
            return x.rsplit('/', 1)[0] or '/'
        a, b = parent(src), parent(dst)
        ta, tb, part = a + '/.andrux-try', b + '/.andrux-try', e['part']
        if a != b:  # a rename inside one folder can't cross a filesystem: no try
            res += [entry(part, 'mkdir ' + ta, ['rmdir ' + ta]),
                entry(part, "stat -c '%d %i' " + ta, capture='TRY%d' % k),
                entry(part, 'mv -n -T %s %s' % (ta, tb), ['mv -n -T %s %s' % (tb, ta)]),
                entry(part, "stat -c '%d %i' " + tb, show=['{TRY%d}' % k]),
                entry(part, 'rmdir ' + tb, ['mkdir ' + tb])]
        res += [entry(part, "stat -c '%d %i' " + src, capture='INO%d' % k),
                entry(part, 'mv -n -T %s %s' % (src, dst), ['mv -n -T %s %s' % (dst, src)]),
                entry(part, "stat -c '%d %i' " + dst, show=['{INO%d}' % k])]
    return res


def words(out, values, draft, page=False, keep_run=False):
    # every word in braces a value or an earlier capture; a capture's word
    # stays, and on a page it and a word still inferred are <NAME>
    caps, missing, unsure = set(), set(), set()
    def fill(s, quoted_ok):
        def rep(m):
            name, q = m.group(1), m.group(2)
            if name in caps:
                if q and not quoted_ok:
                    die('{%s:q} only in a command' % name)
                return '<%s%s>' % (name, q or '') if page else m.group(0)
            if q:
                die('{%s:q}: only a capture is quoted, and %s is none before its use' % (name, name))
            if name not in values:
                missing.add(name)
                return '«%s?»' % name
            grade, val = values[name]
            if grade == 'run':
                # filled by the installer at run time, from its own place
                if not keep_run:
                    die('{%s} is filled by the installer alone, at run time: script, not this form' % name)
                if q:
                    die('{%s:q}: only a capture is quoted' % name)
                return m.group(0)
            if grade == 'inferred':
                unsure.add(name)
                if page:
                    return '<%s>' % name
                return '«%s=%s?»' % (name, val) if draft else val
            return val
        return WORD.sub(rep, s)
    out = renames(out, lambda s: WORD.sub(lambda m: values[m.group(1)][1] if m.group(1) in values
                                          else '«%s?»' % m.group(1), s))
    for e in out:
        if e.get('slot') or e.get('stop'):
            e['slot' if e.get('slot') else 'stop'] = fill(e.get('slot') or e['stop'], False)
            continue
        e['do'] = fill(e['do'], True)
        e['undo'] = [fill(u, True) for u in e['undo']]
        e['show'] = [fill(s, False) for s in e['show']]
        if e.get('fails'):
            e['fails'] = fill(e['fails'], False)
        if e['as'] is not None:
            e['as'] = fill(e['as'], False)
            if not re.fullmatch(r'[0-9]+', e['as']) and not draft:
                die('an entry runs as %r, no number' % e['as'])
        if e['capture']:
            caps.add(e['capture'])
    if missing:
        die('no value for %s' % ', '.join(sorted(missing)))
    if unsure and not draft and not page:
        die('only inferred, so the list is not printed for the phone: %s; --draft prints it marked'
            % ', '.join(sorted(unsure)))
    return out


def fill_caps(s, caps, quoted):
    # a capture's word filled from what its entry printed: {NAME} its text,
    # {NAME:q} each of its lines in single quotes, for a printf line; one
    # code for the rig and for the session that writes the phone's lines in
    for name, text in caps.items():
        # a capture a root line uses, in either form, holds no quote; one no line uses, as the guide's, may
        if quoted and ('{%s:q}' % name in s or '{%s}' % name in s):
            ls = text.split('\n')
            if any("'" in l for l in ls):
                raise ValueError('a line of {%s} holds a quote' % name)
            s = s.replace('{%s:q}' % name, ' '.join("'%s'" % l for l in ls))
        s = s.replace('{%s}' % name, text)
    return s


def read_caps(path):
    # what the captures printed, kept by the session on the phone's day: a
    # line '== NAME', then what that entry printed, to the next such line
    caps, name = {}, None
    for l in pathlib.Path(path).read_text().split('\n'):
        if l.startswith('== '):
            name = l[3:].strip()
            caps[name] = []
        elif name is not None:
            caps[name].append(l)
    return {k: '\n'.join(v).rstrip('\n') for k, v in caps.items()}


def heading(part):
    # a part's title as a heading of a page: its number, then its words,
    # with no colon, which a link to it can't carry
    num, _, words_ = part.partition('. ')
    words_ = words_.replace(': ', ', ').replace(':', '')
    return 'Part %s, %s' % (num, words_[:1].lower() + words_[1:]) if num.isdigit() else words_


def word(n):
    return ('no one two three four five six seven eight nine ten'.split() + [str(n)] * 99)[n] if n < 100 else str(n)


def code(s):
    return '``%s``' % s if '`' in s else '`%s`' % s


def page(out, tmpl, values_path, values):
    if not TITLE:
        die('%s: no title line, so no page' % tmpl)
    steps = [e for e in out if not e['back'] and not e.get('slot') and not e.get('stop')]
    num = {id(e): k for k, e in enumerate(steps, 1)}

    def prose(s):
        # a word in braces in a page's prose: the phone's value, or <NAME> while only inferred
        def rep(m):
            g, v = values.get(m.group(1), ('', None))
            if v is None:
                die('no value for {%s} in a note' % m.group(1))
            return '<%s>' % m.group(1) if g == 'inferred' else v
        return WORD.sub(rep, s)
    for k in list(NOTES):
        NOTES[k] = [prose(s) for s in NOTES[k]]
    SHORT[:] = [prose(s) for s in SHORT]
    kept_by = {e['capture']: num[id(e)] for e in steps if e['capture']}
    use_of = {}
    for e in steps:
        for s in [e['do']] + e['undo'] + e['show']:
            for c in re.findall(r'<([A-Z][A-Z0-9_]*)(?::q)?>', s):
                if c in kept_by:
                    use_of.setdefault(c, num[id(e)])
    used = set()
    for e in out:
        for s in [e['do']] + e['undo'] + e['show'] + [e.get('slot') or '', e.get('stop') or '']:
            used |= set(re.findall(r'<([A-Z][A-Z0-9_]*)>', s))
    inferred = [n for n in sorted(used) if n in values and values[n][0] == 'inferred']
    partial = [num[id(e)] for e in steps if e.get('partial')]
    undos = sum(len(e['undo']) for e in steps)
    backs = [e for e in out if e['back']]
    L = ['# ' + TITLE[0], ''] + NOTES.get(None, [])
    L += ['', '- [[#1. In short]]', '- [[#2. The parts]]', '- [[#3. The steps]]', '- [[#4. The way back]]', '',
          '## 1. In short', ''] + SHORT + ['']
    for e in out:
        if e.get('stop'):
            nxt = [num[id(x)] for x in out[out.index(e) + 1:] if id(x) in num][:1]
            L.append('- **It stops for your word before step %s,** %s.'
                     % (nxt[0] if nxt else 'the end', e['stop'].rstrip('.')))
    for e in out:
        if e.get('slot'):
            L.append('- **%s waits** for %s.' % (heading(e['part']).split(',')[0], e['slot'].rstrip('.')))
    L.append('- **Any other step** that shows something else than it must stops the list there.')
    if inferred:
        L.append('- **%s** until read on the phone, each a placeholder in the steps: %s; where each guess comes '
                 'from is in %s, and the list goes to the phone only once each is read.'
                 % ('One value is still a guess' if len(inferred) == 1 else
                    '%s values are still guesses' % word(len(inferred)).capitalize(),
                    ', '.join('%s, guessed %s' % (code('<%s>' % n), code(values[n][1])) for n in inferred),
                    code(values_path)))
    L.append('- **The way back** is %s read%s and %d commands, the last step\'s first: it takes back every step '
             'done, while its read%s show%s what %s must.' % (word(len(backs)), '' if len(backs) == 1 else 's', undos,
                                                              '' if len(backs) == 1 else 's',
                                                              's' if len(backs) == 1 else '',
                                                              'it' if len(backs) == 1 else 'they'))
    L += ['', '## 2. The parts', '', '%d steps, each one command, one at a time.' % len(steps), '']
    part, first = object(), {}
    for e in out:
        if e['back'] or e['part'] == part:
            continue
        part = e['part']
        ks = [num[id(x)] for x in out if x['part'] == part and id(x) in num]
        span = ('step %d' % ks[0] if len(ks) == 1 else 'steps %d to %d' % (ks[0], ks[-1])) if ks else 'waiting'
        L.append('- [[#%s]], %s' % (heading(part), span))
    L += ['', '## 3. The steps']
    if OPEN:
        L += ['', 'Open the one root shell every step runs in, a block each:']
        for o in OPEN:
            L += ['', '```sh', prose(o), '```']
    part = object()
    for e in out:
        if e['back']:
            continue
        if e['part'] != part:
            part = e['part']
            L += ['', '### ' + heading(part)]
            if NOTES.get(part):
                L += [''] + NOTES[part]
        if e.get('slot'):
            L += ['', '**Waiting** for %s.' % e['slot'].rstrip('.')]
            continue
        if e.get('stop'):
            L += ['', '**Stop here** %s.' % e['stop'].rstrip('.')]
            continue
        k = num[id(e)]
        who = ''
        if e['as']:
            who = (', as your own user, %s, in a shell of yours, not root\'s' % e['as']
                   if values.get('ME_UID', ('', None))[1] == e['as'] else
                   ', as user %s, in a shell of that user, not root\'s' % e['as'])
        L += ['', 'Step %d%s:' % (k, who), '', '```sh', e['do'], '```', '']
        for c in re.findall(r'<([A-Z][A-Z0-9_]*):q>', e['do']):
            L.append('Here %s is each line step %d showed, in single quotes, side by side on this one line.'
                     % (code('<%s:q>' % c), kept_by.get(c, 0)))
        if e['capture']:
            if e['capture'] in use_of:
                L.append('What it shows is kept as %s, for step %d.' % (code('<%s>' % e['capture']),
                                                                         use_of[e['capture']]))
            else:
                L.append('What it shows is yours to read, not compared%s.'
                         % ('; the steps after it check what it made' if e['undo'] else ''))
            if e['capture'] in EXAMPLES:
                ex = EXAMPLES[e['capture']].rstrip('\n')
                L += ['What it showed in a test rig, with the rig\'s values%s:'
                      % ('; a tab shows as four spaces' if '\t' in ex else ''), '', '```text']
                L += ex.replace('\t', '    ').split('\n') + ['```', '']
        elif not e['show']:
            L.append('It shows nothing.')
        else:
            # a capture's placeholder alone on its line stands for all its lines; a value's for its value
            many = any(m and m.group(1) in kept_by for m in
                       (re.fullmatch(r'<([A-Z][A-Z0-9_]*)>', s) for s in e['show']))
            inline = any(re.search(r'<[A-Z][A-Z0-9_]*>', s) for s in e['show'])
            what = ('these lines, each placeholder all the lines it stands for' if many else
                    ('this line' if len(e['show']) == 1 else 'these %d lines' % len(e['show'])) +
                    (', each placeholder its value' if inline else ''))
            L += ['It must show %s:' % what, '', '```text'] + e['show'] + ['```', '']
        if len(e['undo']) == 1:
            L.append('Its undo: %s.' % code(e['undo'][0]))
        elif e['undo']:
            L += ['Its undo, in this order:', ''] + ['- ' + code(u) for u in e['undo']] + ['']
        if e.get('partial'):
            L.append('If it fails, its own undo runs too, on the way back.')
        if L[-1] == '':
            L.pop()
    L += ['', '## 4. The way back', '',
          'Its read%s first: while %s what %s must, the undo of each step done takes the phone back to '
          'where it was, the last step first.' % ('' if len(backs) == 1 else 's',
                                                   'it shows' if len(backs) == 1 else 'they show',
                                                   'it' if len(backs) == 1 else 'they')]
    bp = backs[0]['part'] if backs else None
    if NOTES.get(bp):
        L += NOTES[bp]
    for e in backs:
        L += ['', '```sh', e['do'], '```', '']
        L += (['It must show this line:', '', '```text'] + e['show'] + ['```']) if e['show'] else ['It must show nothing.']
    L += ['', 'Then, from the last step done to the first, each undo below; a step with none is taken back by '
          'another\'s, as an `rmdir` takes a folder\'s owner, mode and label with the folder.',
          'When a step has failed, the way back begins with its own undo if what it makes is there, as a file '
          'a `cp` left half written, then goes on from the step before it%s.'
          % ('; step %s runs its own undo in any case' % ', '.join(str(k) for k in partial) if partial else ''),
          'When an undo fails, or the read shows anything else, stop there: nothing more runs until you or a '
          'session have looked.']
    for e in reversed(steps):
        if not e['undo']:
            continue
        L += ['', 'Step %d\'s undo%s:' % (num[id(e)], ', in this order' if len(e['undo']) > 1 else '')]
        for u in e['undo']:
            L += ['', '```sh', u, '```']
    return '\n'.join(L).rstrip('\n') + '\n'



UNDO_FORMS = (re.compile(r'rmdir (/\S+)'), re.compile(r'rm (/\S+)'), re.compile(r'rm -f (/\S+)'),
              re.compile(r'mv -n -T (/\S+) (/\S+)'), re.compile(r'\[ ! -d (/\S+) \] \|\| rmdir \1'),
              re.compile(r'\[ ! -x (/\S+)/usr/bin/pacman \] \|\| \1/usr/bin/pacman --config (/\S+) -Rn --noconfirm \$\(\1/usr/bin/pacman --config \2 -Qq\) > /dev/null'))


def sq(s):
    # one word for sh, in single quotes, a quote inside as '\''
    return "'" + s.replace("'", "'\\''") + "'"


def script(out, tmpl, values_path, runner):
    # the installer: RUNNER, rig/install.sh.in or wherever it lives, with the
    # list put in at its line #@list, one call a line: k a read of the way
    # back, p a part, e an entry; each word in braces left for the runner,
    # {SRC} from its own place and a capture's from what its entry printed
    # the root, the layout file's, wherever the runner names it
    text = pathlib.Path(runner).read_text().replace('@ROOT@', ROOT)
    for mark in ('#@made', '#@list', '#@total', '#@base'):
        if text.count(mark) != 1:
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
            for m in WORD.finditer(s):
                if m.group(2):
                    die('{%s:q} has no place in the installer' % m.group(1))
                if m.group(1) != 'SRC' and m.group(1) not in caps:
                    die('{%s} in %r: neither SRC nor an earlier capture' % (m.group(1), s))
        for u in e['undo']:
            if not any(f.fullmatch(u) for f in UNDO_FORMS):
                die('an undo the installer\'s --undo can\'t guard by the phone\'s state: %r' % u)
        if e['capture']:
            caps.add(e['capture'])
    for e in out:
        if e['back']:
            lines.append(' '.join(['k', sq(e['do'])] + [x for s in e['show'] for x in ('s', sq(s))]))
    for e in out:
        if e['back']:
            continue
        if e['part'] != part:
            part = e['part']
            lines.append('p ' + sq(part))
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
        if e.get('when'):
            w += ['w', e['when'][0], sq(e['when'][1])]
        lines.append(' '.join(w))
        total += 1
    lines.append('end')
    made = '# made by installer/lines.py script from %s, sha256 %s, and its runner %s, sha256 %s' % (
        os.path.basename(tmpl), hashlib.sha256(pathlib.Path(tmpl).read_bytes()).hexdigest()[:16],
        os.path.basename(runner), hashlib.sha256(pathlib.Path(runner).read_bytes()).hexdigest()[:16])
    text = text.replace('#@made', made).replace('#@total', 'TOTAL=%d' % total).replace('#@list', '\n'.join(lines))
    text = text.replace('#@base', "BASE='%s'" % ' '.join(PKGS))
    sys.stdout.write(text)


def main(argv):
    if len(argv) < 4 or argv[1] not in ('phone', 'json', 'page', 'script'):
        die('usage: phase-lines.py phone|json|page|script TEMPLATE VALUES [RUNNER] [--draft] [--caps FILE] [--check PAGE]')
    if argv[1] == 'script':
        if len(argv) != 5:
            die('usage: phase-lines.py script TEMPLATE VALUES RUNNER')
        script(words(template(argv[2]), read_values(argv[3]), False, keep_run=True), argv[2], argv[3], argv[4])
        return
    if argv[1] == 'page':
        for k, a in enumerate(argv[4:], 4):
            if a == '--example':
                name, _, f = argv[k + 1].partition('=')
                EXAMPLES[name] = pathlib.Path(f).read_text()
        values = read_values(argv[3])
        text = page(words(template(argv[2]), values, True, page=True), argv[2], argv[3], values)
        if '--check' in argv[4:]:
            have = pathlib.Path(argv[argv.index('--check') + 1]).read_text().split('\n')
            want = text.split('\n')
            for k, (a, b) in enumerate(zip(have, want), 1):
                if a != b:
                    die('the page differs from the list at its line %d: %r, where the list gives %r' % (k, a, b))
            if len(have) != len(want):
                die('the page has %d lines, the list gives %d' % (len(have), len(want)))
            print('the page is the list\'s, line for line: %d lines' % len(want))
            return
        sys.stdout.write(text)
        return
    draft = '--draft' in argv[4:]
    caps = read_caps(argv[argv.index('--caps') + 1]) if '--caps' in argv[4:] else {}
    if argv[1] == 'json' and draft:
        die('--draft is the phone\'s form alone')
    out = words(template(argv[2]), read_values(argv[3]), draft)
    if argv[1] == 'json':
        for k, e in enumerate(out, 1):
            print(json.dumps(dict(e, n=k)))
        return
    part, k = None, 0
    for e in out:
        if e['back']:
            continue
        if e['part'] != part:
            part = e['part']
            print('\n== %s' % part)
        if e.get('slot'):
            print('   --  WAITING for %s' % e['slot'])
            continue
        if e.get('stop'):
            print('   --  STOP: %s' % e['stop'])
            continue
        k += 1
        if caps:
            e = dict(e, do=fill_caps(e['do'], caps, True), undo=[fill_caps(u, caps, True) for u in e['undo']],
                     show=[fill_caps(x, caps, False) for x in e['show']])
        print('%4d  %s' % (k, e['do']))
        if e['as']:
            print('        as      %s, in a shell of that user' % e['as'])
        if e['capture']:
            print('        keep    what it prints, as {%s}' % e['capture'])
        for s in e['show']:
            print('        shows   %s' % s)
        for u in e['undo']:
            print('        undo    %s' % u)
        if e.get('partial'):
            print('        partial its undo runs on the way back even when it fails')
        if e.get('fails'):
            print('        fails   %s' % e['fails'])
        if e.get('when'):
            print('        when    {%s} is %s; else passed over' % tuple(e['when']))
    print('\n== The way back: these first, then each undo above, from the last entry done to the first')
    for e in out:
        if e['back']:
            print('      %s' % e['do'])
            for s in e['show']:
                print('        shows   %s' % s)


if __name__ == '__main__':
    main(sys.argv)
