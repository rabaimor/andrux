# lines_steps.py: lines.py's generated steps, each a template's @word: the
# tree's files' sums, the base's lines from base-layout, root's, the
# release's sums, apk's bootstrap, the labels, the owners' fixes and the
# read back. {BB} is the release's busybox, for what an older Android lacks.
from lines_common import *


def copies():
    # the files base-layout lines copies in, by their place under the root
    out = []
    for l in tool('lines', src=True):
        w = l.split()
        if w[0] == 'cp' and len(w) == 3 and w[1].startswith(FROM + '/'):
            out.append(w[1][len(FROM) + 1:])
    return out


def srcsums(part):
    # the sources' sums before anything is written: a sync that is behind stops the list at its start
    rels = copies()
    sums = ['%s  {SRC}/%s' % (hashlib.sha256((TREE / r).read_bytes()).hexdigest(), r) for r in rels]
    return dict(entry(part, '{BB} sha256sum ' + ' '.join('{SRC}/' + r for r in rels), show=sums),
                fails='a file of the release is not the one this list was made from: push the release again, whole')


USERS = re.compile(r'\[ -e (\S+) \] \|\| \[ -L \1 \] \|\| \S+/base-layout (passwd|group|shadow) > \1\.new')
USERS_PUT = re.compile(r'\[ ! -s (\S+)\.new \] \|\| mv -n \1\.new \1')


def base(part):
    lines = tool('lines', src=True)
    if not lines or lines[0] != 'mkdir ' + ROOT:
        die('base-layout lines no longer begins with mkdir %s' % ROOT)
    for l, w in zip(lines[1:4], ('chown', 'chmod', 'chcon')):
        if l.split()[0] != w or not l.endswith(' ' + ROOT):
            die('base-layout lines: the root\'s %s is no longer its line %d: %s' % (w, lines.index(l) + 1, l))
    out = [entry(part, 'mkdir {STAGE}', ['rmdir {STAGE}'])]
    out += [entry(part, l[:-len(ROOT)] + '{STAGE}') for l in lines[1:4]]
    out.append(entry(part, "stat -c '%d %i' {STAGE}", capture='STAGE_INODE'))
    out.append(entry(part, '{BB} mv -n -T {STAGE} ' + ROOT, ['{BB} mv -n -T %s {STAGE}' % ROOT]))
    out.append(entry(part, "stat -c '%d %i' " + ROOT, show=['{STAGE_INODE}']))
    copied, summed, i = [], False, 4
    while i < len(lines):
        l = lines[i]
        m = USERS.fullmatch(l)
        if m:
            path, kind = m.group(1), m.group(2)
            n = USERS_PUT.fullmatch(lines[i + 1]) if i + 1 < len(lines) else None
            if not n or n.group(1) != path:
                die('base-layout lines: the line after %s is not its put: %s' % (path, lines[i + 1:i + 2]))
            if not summed:
                if not copied:
                    die('base-layout lines: no file copied before the users\' files')
                sums = []
                for c in copied:
                    data = (TREE / c[len(ROOT) + 1:]).read_bytes()
                    sums.append('%s  %s' % (hashlib.sha256(data).hexdigest(), c))
                out.append(entry(part, '{BB} sha256sum ' + ' '.join(copied), show=sums))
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
                die('base-layout lines: a file copied after the users\' files: ' + l)
            out.append(entry(part, 'cp {SRC}%s %s' % (w[1][len(FROM):], w[2]), ['rm ' + w[2]]))
            copied.append(w[2])
        elif w[0] in ('chown', 'chmod', 'chcon'):
            out.append(entry(part, l))
        else:
            die('a line of base-layout lines whose undoing is not known here: ' + l)
        i += 1
    if not summed:
        die('base-layout lines: no users\' files at its end')
    # the undoings backwards; the stage's two stand for the tool's one rmdir of the root
    got = []
    for e in reversed(out):
        for u in e['undo']:
            if u == '{BB} mv -n -T %s {STAGE}' % ROOT or re.fullmatch(r'rm -f \S+\.new', u):
                continue
            got.append('rmdir ' + ROOT if u == 'rmdir {STAGE}' else u)
    want = tool('undo')
    if got != want:
        for k, (g, w) in enumerate(zip(got + [''] * len(want), want + [''] * len(got))):
            if g != w:
                die('the undoings backwards differ from base-layout undo at line %d: %r, the tool %r' % (k + 1, g, w))
    return out


def root(part):
    # the empty root: made in {STAGE}, given its owner, mode and label, renamed
    # up, so it keeps that folder's encryption policy; the packages fill it
    lines = tool('lines', src=True)
    if not lines or lines[0] != 'mkdir ' + ROOT:
        die('base-layout lines no longer begins with mkdir %s' % ROOT)
    for l, w in zip(lines[1:4], ('chown', 'chmod', 'chcon')):
        if l.split()[0] != w or not l.endswith(' ' + ROOT):
            die('base-layout lines: the root\'s %s is no longer its line %d: %s' % (w, lines.index(l) + 1, l))
    out = [entry(part, 'mkdir {STAGE}', ['rmdir {STAGE}'])]
    out += [entry(part, l[:-len(ROOT)] + '{STAGE}') for l in lines[1:4]]
    out.append(entry(part, "stat -c '%d %i' {STAGE}", capture='STAGE_INODE'))
    out.append(entry(part, '{BB} mv -n -T {STAGE} ' + ROOT, ['{BB} mv -n -T %s {STAGE}' % ROOT]))
    out.append(entry(part, "stat -c '%d %i' " + ROOT, show=['{STAGE_INODE}']))
    return out


def labels(part):
    # every path's label from the base's own file_contexts, by busybox's
    # setfiles, as a Linux with SELinux labels a system just put in place;
    # owners and modes are the packages' own. Then a second run that only
    # names what it would still change, and so must print nothing. A file
    # made later takes its folder's label. The packages' removal takes every
    # label away with its file, so no undo of its own
    spec = '%s/%s/selinux/targeted/contexts/files/file_contexts' % (ROOT, layout_value('SYSCONFDIR'))
    line = '%s/setfiles %%s%s %s' % (FOLDERS['SBIN'], spec, ROOT)
    return [dict(entry(part, line % '-q '), fails='setfiles could not label the tree: without system_file on them, only root could run its programs'),
            dict(entry(part, line % '-q -n -o - '), fails='a path kept another label than file_contexts gives it: each named above')]


# the base by name, as apk puts it in and the way back takes it out: base,
# the meta package, every dependency apk resolves for it beside it
PKGS = ('base',)

# the base's recipes, each needing the ones before it: what the static programs
# hold inside, openssl above all, is built for the owner's folders too
BUILDS = 'android-system libbionic-compat pkgconf zlib openssl ca-certificates busybox baselayout dinit opentmpfiles apk-tools bionicbox base'.split()


def builds(part):
    # one step a recipe, by Alpine's own command, its words in a log of its
    # own; one built already is passed over by abuild itself
    return [dict(entry(part, 'cd {WORK}/recipes/main/%s && sh {WORK}/view abuild -k -F rootbld > {WORK}/log/%s.txt 2>&1 && echo built' % (r, r), show=['built']),
                 fails='%s was not built: the end of {WORK}/log/%s.txt says why; begun again, the build goes on here' % (r, r)) for r in BUILDS]


def relsums(part):
    # the folder of packages held against its own SHA256SUMS before anything
    # is written, the key and the phone's processor's alone: what a copy cut
    # short or a file changed since shows. Whether the packages are their
    # signer's is apk's to check, by the key. No sum and no version stands in
    # the installer, so one installer fits every folder
    sums = "grep -E '  (keys|{ARCH})/' {SRC}/SHA256SUMS"
    return [dict(entry(part, "grep -c '  {ARCH}/APKINDEX.tar.gz$' {SRC}/SHA256SUMS", show=['1']),
                 fails="the folder of packages has no SHA256SUMS that names this processor's index: installer/release.sh makes it"),
            dict(entry(part, "cd {SRC} && ! %s | {BB} sha256sum -c 2>&1 | grep -v ': OK$'" % sums),
                 fails='a file of the folder of packages is not what its SHA256SUMS says: copy the folder again, whole')]


def bootstrap(part):
    # the base put in by name by the release's own apk, from the release as
    # its one repository, the index checked against the release's key, put in
    # the root first. The way back: busybox's applet links, which its install
    # script made and apk's database never lists, then the installed apk
    # takes out everything installed, the base and every package since, in
    # one transaction, so none is left depending on another; then what apk,
    # the base's install scripts and its first start leave, initrc's
    # machine-id and dinit's log, the key's step's undoing. run and var/cache
    # go whole, whatever they hold: Linux empties the one at every start and
    # may empty the other at any time
    key = '{KEY}'
    etc, lib, var = layout_value('SYSCONFDIR'), layout_value('LIBDIR'), layout_value('LOCALSTATEDIR')
    E, L, V = ROOT + '/' + etc, ROOT + '/' + lib, ROOT + '/' + var
    gone = lambda d: '[ ! -d %s ] || rmdir %s' % (d, d)
    # etc's own parents first, in a layout that has any
    above = [ROOT + '/' + etc[:i] for i, c in enumerate(etc) if c == '/']
    out = [entry(part, 'mkdir ' + d, [gone(d)]) for d in (*above, E, E + '/apk', E + '/apk/keys')]
    left = [*('rm -f %s/dinit.d/boot.d/%s' % (E, s) for s in ('sud', 'phone-down')), gone(E + '/dinit.d/boot.d'), gone(E + '/dinit.d'),
            *('rm -f %s/%s%s' % (E, f, b) for f in ('passwd', 'group', 'shadow') for b in ('', '-')),
            'rm -f %s/machine-id' % E, 'rm -rf %s/%s' % (ROOT, layout_value('RUNSTATEDIR')),
            'rm -f %s/apk/world' % E, 'rm -f %s/apk/arch' % E, gone(E + '/apk/protected_paths.d'),
            'rm -f %s/apk/keys/%s' % (E, key)]
    for f in ('installed', 'lock', 'scripts.tar.gz', 'triggers'):
        left.append('rm -f %s/apk/db/%s' % (L, f))
    left += [gone(L + '/apk/db'), gone(L + '/apk/exec'), gone(L + '/apk'), gone(L), gone(ROOT + '/' + layout_value('PREFIX')),
             'rm -f %s/log/apk.log' % V, 'rm -f %s/log/dinit.log' % V, gone(V + '/log'), 'rm -rf %s/cache' % V, gone(V)]
    out.append(entry(part, 'cp {SRC}/keys/%s %s/apk/keys/%s' % (key, E, key), left))
    # its root and no chroot are compiled into this apk; no repository but
    # the release, and none on the way back, so it asks no network
    apk = '--repositories-file /dev/null'
    # the packages go first, while the links their own scripts call still
    # stand; then etc/shells, which busybox's remove-shell in them makes anew;
    # then the links, which no package owns, and their folder
    links = ['[ ! -d %s ] || ls -l %s | {BB} awk \'$(NF - 1) == "->" && ($NF == "%s/busybox" || $NF == "%s/busybox.suid") { print "%s/" $(NF - 2) }\' | {BB} xargs -r rm' % (
        d, d, FOLDERS['BIN'], FOLDERS['BIN'], d) for d in BINS]
    # a package put in from its own file stands in world as name><checksum,
    # which del knows as no package: the name alone is given
    own = FOLDERS['SBIN'] + '/apk'
    undo = '[ ! -x %s ] || %s %s --quiet del $(sed "s/[@<>=~].*//" %s/apk/world)' % (own, own, apk, E)
    out.append(dict(entry(part, '{SRC}/{ARCH}/apk %s --initdb --arch {ARCH} --keys-dir %s/apk/keys -X {SRC} --quiet add %s' % (
                        apk, E, ' '.join(PKGS)), [undo, 'rm -f %s/shells' % E, *links, *map(gone, BINS)]),
                    partial=True,
                    fails='apk did not put the base in: what it showed above says why'))
    out.append(dict(entry(part, '%s %s info -e %s' % (own, apk, ' '.join(PKGS)), show=list(PKGS)),
                    fails='the base is not all in apk\'s database: the one missing from what it showed'))
    # the folder stays apk's repository; the runner's e leaves it out of
    # --undo once its owner has written another
    out.append(entry(part, "printf '%%s\\n' '{SRC}' > %s/apk/repositories" % E, ['rm -f %s/apk/repositories' % E]))
    return out


def table():
    # the tree's table, base/layout in its lib: path -> (kind, owner, group, mode, label)
    words, rows = {}, {}
    for raw in (TREE / layout_value('LIBDIR') / 'base/layout').read_text().splitlines():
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
            entry(part, 'set -- $(ls -1Zd %s) && echo $1' % path, capture='LAB%d' % k),
            entry(part, 'chown %s:%s %s' % (o, g, path), ['chown {OWN%d} %s' % (k, path)]),
            entry(part, 'chmod %s %s' % (m, path), ['chmod {MODE%d} %s' % (k, path)]),
            entry(part, 'chcon %s %s' % (lab, path), ['chcon {LAB%d} %s' % (k, path)])]


def read(part):
    # each line base-layout read prints, with as many of expect's lines as
    # it names paths: a stat line for the paths but the links, then for the
    # links a stat line without the label, a line of ls -Z for each one's own
    # label, and readlink
    r, x = tool('read'), tool('expect')
    if not r or not r[0].startswith("stat -c '"):
        die('base-layout read no longer begins with its stat line')
    out, k = [], 0
    for line in r:
        n = sum(1 for w in line.replace(';', ' ').split() if w.startswith('/'))
        out.append(entry(part, line, show=x[k:k + n]))
        k += n
    if k != len(x):
        die('base-layout expect prints %d lines for %d names' % (len(x), k))
    return out
