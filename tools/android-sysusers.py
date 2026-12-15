#!/usr/bin/env python3
"""android-sysusers.py HEADER LABEL: Android's own users and groups as a
sysusers.d file, on stdout, from AOSP's android_filesystem_config.h.

Every fixed id AOSP's header defines, named as bionic names it, so etc/passwd
and etc/group hold the same names every libc on the phone answers, the base's
static one, built with the NDK, and the phone's own alike. The rules are AOSP's
own, build/make/tools/fs_config/fs_config_generator.py, which makes bionic's
table from the same header: every '#define AID_...' but AID_UNUSED<n>..., AID_APP...
and AID_USER..., and none ending in _START or _END; its name the rest in lower
case, three old names fixed up. Each id is a user and a group of one number, as
bionic answers both. LABEL says which header it was, its tag and sum, for the
file's head. Reads nothing else and holds no path.
"""
import re
import sys

SKIP = [re.compile(r'AID_UNUSED[0-9].*'), re.compile(r'AID_APP'), re.compile(r'AID_USER')]
FIXUPS = {'media_drm': 'mediadrm', 'media_ex': 'mediaex', 'media_codec': 'mediacodec'}
DEFINE = re.compile(r'\s*#define\s+AID_')


def ids(text):
    by_name, by_num, out = {}, {}, []
    for line in text.splitlines():
        if not DEFINE.match(line):
            continue
        chunks = line.split()
        ident, value = chunks[1], chunks[2]
        if any(s.match(ident) for s in SKIP) or ident.endswith(('_START', '_END')):
            continue
        if not value.isdigit():
            sys.exit('android-sysusers: %s is %s, no number' % (ident, value))
        name = ident[len('AID_'):].lower()
        name = FIXUPS.get(name, name)
        num = int(value)
        if len(name) > 31 or name in by_name or num in by_num:
            sys.exit('android-sysusers: %s, %d: a name too long or used twice' % (name, num))
        by_name[name] = num
        by_num[num] = name
        out.append((num, name))
    return sorted(out)


def main():
    if len(sys.argv) != 3:
        sys.exit('usage: android-sysusers.py HEADER LABEL')
    with open(sys.argv[1]) as f:
        rows = ids(f.read())
    if not rows:
        sys.exit('android-sysusers: no AID in %s' % sys.argv[1])
    print('# android.conf: Android\'s own users and groups, AOSP\'s fixed ids, %d of them,' % len(rows))
    print('# made by tools/android-sysusers.py from android_filesystem_config.h, %s.' % sys.argv[2])
    print('# Each a user and a group of one number, named as bionic names it.')
    for num, name in rows:
        print('u %s %d - -' % (name, num))


main()
