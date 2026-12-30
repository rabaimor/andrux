#!/bin/sh
# installer-current.sh: install, at the top of the repository, is the one its
# sources make now, installer/lines.py's; 1 when it is behind, with how to
# make it anew. It needs python3 and /usr/bin/mksh; two seconds.
#   sh test/installer-current.sh
top=$(cd "$(dirname "$0")/.." && pwd -P) || exit 2
t=$(mktemp) || exit 2
trap 'rm -f "$t"' EXIT
cd "$top" || exit 2
python3 -I -B installer/lines.py script installer/install.tmpl installer/install.values installer/install.sh.in > "$t" || exit 2
cmp -s "$t" install && exit 0
echo "install is behind its sources; make it anew:"
echo "  python3 -I -B installer/lines.py script installer/install.tmpl installer/install.values installer/install.sh.in > install"
exit 1
