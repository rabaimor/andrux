# lines.py: a list of single root commands for one phone, made from a
# template and that phone's values: installer/install.tmpl, whose head says
# the format, and a values file, installer/install.values for the installer.
# The base's part is base-layout's own lines, run here from this tree, so
# the list can't drift from the table, tree/usr/lib/base/layout.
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
# Checked before anything is printed: every line base-layout prints for
# the base has a form whose undoing is known here, and those undoings, read
# backwards, are exactly base-layout's own undo. A capture's word is left
# in braces: the installer or a rig fills it from what the entry printed.
# It runs on a Linux machine with mksh, Android's own sh, at /usr/bin/mksh.
import json, os, pathlib, sys
# the parts beside this file, by topic; -I leaves this folder out of the path
sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from lines_common import *
from lines_template import template, words, fill_caps, read_caps
from lines_page import page
from lines_script import script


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
        cond = ('when    {%s} is %s; else passed over' % tuple(e['when']) if e.get('when') else
                'unless  {%s} is %s, or was never kept' % tuple(e['unless']) if e.get('unless') else None)
        if e.get('ask'):
            a = e['ask']
            print('%4d  asks: %s [%s]' % (k, a['text'], a['default']))
            print('        keep    the answer, as {%s}%s' % (a['name'], a['option'] and ', or %s beforehand' % a['option'] or ''))
            if cond:
                print('        ' + cond)
            continue
        if e.get('password'):
            print('        the password of %s, asked hidden and twice, on the input of:' % e['password'])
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
        if cond:
            print('        ' + cond)
    print('\n== The way back: these first, then each undo above, from the last entry done to the first')
    for e in out:
        if e['back']:
            print('      %s' % e['do'])
            for s in e['show']:
                print('        shows   %s' % s)


if __name__ == '__main__':
    main(sys.argv)
