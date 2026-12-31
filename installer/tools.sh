#!/bin/sh
# tools.sh: the folder of tools installer/build.tmpl starts from, made on the
# machine that has the packages: release.sh's folder of what builds the base,
# with everything apk resolves for it, the recipes and this project's own
# installer in recipes.tar.gz, and build itself.
#
# usage: tools.sh REPO KEY OUT ARCH[,ARCH...] RECIPES [PACKAGE...]
#   REPO, KEY, OUT and ARCH as release.sh takes them
#   RECIPES  the recipes' repository, a git folder: its last commit is taken
#   PACKAGE  one beyond the base, for build --add: its recipe, those of what it
#            needs, and the tools they are built with, come with the rest
# From PATH: git, python3 and what release.sh needs. Holds no path of its own.
set -eu
die() { echo "tools.sh: $*" >&2; exit 1; }
[ $# -ge 5 ] || die "usage: tools.sh REPO KEY OUT ARCH[,ARCH...] RECIPES [PACKAGE...]"
here=$(cd "$(dirname "$0")/.." && pwd -P)
REPO=$1 KEY=$2 ARCHES=$4 RECIPES=$5
case $3 in /*) OUT=$3 ;; *) OUT=$(pwd -P)/$3 ;; esac
shift 5
# the recipes of the list, in its order, from the generator's own words
recipes=$(sed -n "s/^BUILDS = '\(.*\)'\.split()$/\1/p" "$here/installer/lines_steps.py")
[ -n "$recipes" ] || die "no BUILDS in lines_steps.py"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
more= tools=
if [ $# -gt 0 ]; then
	mkdir "$t/all"
	git -C "$RECIPES" archive HEAD main | tar x -C "$t/all"
	more=$(python3 -I -B "$here/installer/order.py" "$t/all/main" "$here/default.layout" "$@") || exit 1
	tools=$(python3 -I -B "$here/installer/order.py" --tools "$t/all/main" "$here/default.layout" "$@") || exit 1
fi
sh "$here/installer/release.sh" "$REPO" "$KEY" "$OUT" "$ARCHES" baselayout busybox-binsh abuild abuild-rootbld build-base \
	perl m4 meson ninja cargo libc++-static $tools > /dev/null
git -C "$RECIPES" archive HEAD $(for r in $recipes $more; do echo "main/$r"; done | sort -u) $(git -C "$RECIPES" ls-tree --name-only HEAD main/ | grep -E '\.(sh|py)$') | tar x -C "$t"
mkdir "$t/andrux"
git -C "$here" archive HEAD installer tree default.layout tree-for-layout.py test/size-check.sh | tar x -C "$t/andrux"
tar cz --owner=0 --group=0 -C "$t" -f "$OUT/recipes.tar.gz" main andrux
python3 -I -B "$here/installer/lines.py" script "$here/installer/build.tmpl" "$here/installer/build.values" "$here/installer/build.sh.in" > "$OUT/build"
cd "$OUT"
sha256sum recipes.tar.gz build >> SHA256SUMS
du -sh .
