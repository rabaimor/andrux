# lines_template.py: lines.py's reading of a template into its entries,
# the words filled from a values file, and a capture's text filled in.
from lines_common import *
from lines_steps import base, root, relsums, builds, bootstrap, labels, read, srcsums, fix


def template(path):
    out, part, cur = [], None, None
    for n, raw in enumerate(pathlib.Path(path).read_text().splitlines(), 1):
        if not raw.strip() or raw.lstrip().startswith('#'):
            continue
        # the root, the layout file's, wherever the list names it
        raw = raw.replace('{ROOT}', ROOT)
        for w, d in FOLDERS.items():
            raw = raw.replace('{%s}' % w, d)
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
        elif key in ('when', 'unless'):
            w = rest.split(None, 1)
            if cur is None or len(w) != 2 or cur.get('when') or cur.get('unless') or not re.fullmatch(r'[A-Z][A-Z0-9_]*', w[0]):
                die('%s, line %d: %s NAME TEXT, one condition, after an entry' % (path, n, key))
            if not any(w[0] in (e['capture'], (e.get('ask') or {}).get('name')) for e in out if e is not cur):
                die('%s, line %d: %s %s: no earlier entry keeps that word' % (path, n, key, w[0]))
            cur[key] = w
        elif key == 'ask':
            w = rest.split(None, 3)
            if len(w) != 4 or not re.fullmatch(r'[A-Z][A-Z0-9_]*', w[0]) or w[1] not in ('user', 'groups'):
                die('%s, line %d: ask NAME user|groups DEFAULT QUESTION' % (path, n))
            cur = dict(entry(part, ''), ask={'name': w[0], 'kind': w[1], 'default': w[2], 'text': w[3], 'option': None})
            out.append(cur)
        elif key == 'option':
            if cur is None or not cur.get('ask') or cur['ask']['option'] or not re.fullmatch(r'--[a-z]+', rest):
                die('%s, line %d: option --WORD, once, after an ask' % (path, n))
            cur['ask']['option'] = rest
        elif key == 'password':
            w = rest.split(None, 1)
            if len(w) != 2 or not re.fullmatch(r'[a-z]+|\{[A-Z]+\}', w[0]):
                die('%s, line %d: password USER CMD, a name or a word that holds one' % (path, n))
            cur = dict(entry(part, w[1]), password=w[0])
            out.append(cur)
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
        elif key == '@labels':
            out += labels(part)
            cur = None
        elif key == '@relsums':
            out += relsums(part)
            cur = None
        elif key == '@builds':
            out += builds(part)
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
        if e.get('ask'):
            e['ask'].update(default=fill(e['ask']['default'], False), text=fill(e['ask']['text'], False))
            caps.add(e['ask']['name'])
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
