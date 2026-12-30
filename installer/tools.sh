#!/bin/sh
# tools.sh: the folder of tools installer/build.tmpl starts from, made on the
# machine that has the packages: release.sh's folder of what builds the base,
# with everything apk resolves for it, the recipes and this project's own
# installer in recipes.tar.gz, and build itself.
#
# usage: tools.sh REPO KEY OUT ARCH[,ARCH...] RECIPES
#   REPO, KEY, OUT and ARCH as release.sh takes them
#   RECIPES  the recipes' repository, a git folder: its last commit is taken
# From PATH: git, python3 and what release.sh needs. Holds no path of its own.
set -eu
die() { echo "tools.sh: $*" >&2; exit 1; }
[ $# = 5 ] || die "usage: tools.sh REPO KEY OUT ARCH[,ARCH...] RECIPES"
here=$(cd "$(dirname "$0")/.." && pwd -P)
case $3 in /*) OUT=$3 ;; *) OUT=$(pwd -P)/$3 ;; esac
# the recipes of the list, in its order, from the generator's own words
recipes=$(sed -n "s/^BUILDS = '\(.*\)'\.split()$/\1/p" "$here/installer/lines_steps.py")
[ -n "$recipes" ] || die "no BUILDS in lines_steps.py"
sh "$here/installer/release.sh" "$1" "$2" "$OUT" "$4" baselayout busybox-binsh abuild abuild-rootbld build-base \
	perl m4 meson ninja cargo libc++-static > /dev/null
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
git -C "$5" archive HEAD $(for r in $recipes; do echo "main/$r"; done) $(git -C "$5" ls-tree --name-only HEAD main/ | grep '\.sh$') | tar x -C "$t"
mkdir "$t/andrux"
git -C "$here" archive HEAD installer tree default.layout tree-for-layout.py test/size-check.sh | tar x -C "$t/andrux"
tar cz --owner=0 --group=0 -C "$t" -f "$OUT/recipes.tar.gz" main andrux
python3 -I -B "$here/installer/lines.py" script "$here/installer/build.tmpl" "$here/installer/build.values" "$here/installer/build.sh.in" > "$OUT/build"
cd "$OUT"
sha256sum recipes.tar.gz build >> SHA256SUMS
du -sh .
