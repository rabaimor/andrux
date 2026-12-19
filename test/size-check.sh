#!/bin/sh
# size-check.sh FOLDER...: every source file under each FOLDER past 300
# lines, said, and 1; 0 when none is. AGENTS.md: a source file past 300
# lines splits by topic, and a check fails the build that keeps one.
# bionicbox/build.sh runs it on its sources before it builds.
max=300
bad=0
for d in "$@"; do
	for f in $(find "$d" -type f \( -name '*.rs' -o -name '*.sh' -o -name '*.py' -o -name '*.c' -o -name '*.in' \) | sort); do
		n=$(wc -l < "$f")
		if [ "$n" -gt "$max" ]; then echo "size-check: $f has $n lines, past $max: split it by topic"; bad=1; fi
	done
done
exit $bad
