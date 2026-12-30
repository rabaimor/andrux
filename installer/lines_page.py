# lines_page.py: lines.py's page mode: the list for one phone as a page in
# Markdown, its title and notes, every step, then the way back.
from lines_common import *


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
        if e.get('ask'):
            L += ['', 'Step %d asks: %s Without an answer: %s.' % (k, e['ask']['text'], code(e['ask']['default']))]
            continue
        who = ', given %s and the password typed' % e['password'] if e.get('password') else ''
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
