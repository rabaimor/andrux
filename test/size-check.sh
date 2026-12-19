#!/bin/sh
# size-check.sh [FOLDER...]: every hand-written source file past 300 lines,
# said, and 1; 0 when none is. AGENTS.md: a source file past 300 lines
# splits by topic, and a check fails the build that keeps one. Without a
# FOLDER, the whole repository this file is in.
# Both builds run it whole before they make anything: bionicbox/build.sh, and
# installer/lines.py script, which makes the installer.
#
# A source: a file named .rs .sh .py .c .h .in .tmpl .toml .values, or one
# whose first line starts with #!, as tree/usr/bin's programs. Skipped:
# - install, at the top, made by installer/lines.py from installer/'s sources;
# - Cargo.lock, made by cargo;
# - .git and private, the working documents' link, never the project's code;
# - every .md, the docs, held to their sizes elsewhere.
max=300
top=$(cd "$(dirname "$0")/.." && pwd -P)
[ $# -gt 0 ] || set -- "$top"
bad=0
for d in "$@"; do
	for f in $(find "$d" \( -name .git -o -name private \) -prune -o -type f ! -name '*.md' ! -name Cargo.lock ! -path "$top/install" -print | sort); do
		case $f in
		*.rs|*.sh|*.py|*.c|*.h|*.in|*.tmpl|*.toml|*.values) ;;
		*) [ "$(head -c 2 "$f")" = '#!' ] || continue ;;
		esac
		n=$(wc -l < "$f")
		if [ "$n" -gt "$max" ]; then echo "size-check: $f has $n lines, past $max: split it by topic"; bad=1; fi
	done
done
exit $bad
