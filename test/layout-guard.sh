#!/bin/bash
# layout-guard.sh: no path of the default layout in anything built, the
# release's guard: AGENTS.md's "no hardcoded paths in build scripts; built
# binaries carry their system's paths compiled in". The base is built for a
# second layout, ROOT=/data/other, and every file that comes out, each
# package's names and contents and the installer made from them, must hold no
# /data/sysroot; every recipe and build script, the base's and the seed's,
# must not write it either: the build entry points by name, never the
# packages line's one-off run scripts. The release ships only once this passes.
#
#   NDK=<ndk> COMPAT_SRC=<compat library source> \
#     bash test/layout-guard.sh <base build folder> <seed folder> [ARCH]
#
# The base build folder holds pack.sh, layout.sh and the base's recipes, as
# the packages line keeps them; the seed folder holds termux-packages/. ARCH
# is aarch64 unless named: paths do not differ by processor. The build goes
# into the base folder's pkgs/guard-ARCH/ and work/guard-ARCH/, the layout's
# own name, beside the default's and never into release/; both are removed
# at the end unless GUARD_KEEP is set. Exit 0 only when nothing is found.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
[ $# -ge 2 ] && [ -x "$1/pack.sh" ] && [ -r "$1/layout.sh" ] && [ -d "$2/termux-packages" ] || {
	echo "usage: NDK= COMPAT_SRC= bash test/layout-guard.sh <base build folder> <seed folder> [ARCH]" >&2; exit 2; }
B=$(cd "$1" && pwd); S=$(cd "$2" && pwd); A=${3:-aarch64}
: "${NDK:?NDK, the NDK the base builds with}" "${COMPAT_SRC:?COMPAT_SRC, the compat library's source}"
OLD=$(sed -n 's/^ROOT=//p' "$here/default.layout")
NEW=/data/other
[ -n "$OLD" ] && [ "$OLD" != "$NEW" ] || { echo "default.layout names no ROOT, or $NEW itself" >&2; exit 2; }
T=$(mktemp -d /tmp/layout-guard.XXXXXX) || exit 2
G=$T/guard.layout
{ echo "ROOT=$NEW"; grep -v '^ROOT=' "$here/default.layout"; } > "$G"
found=0
hit() { echo "FOUND: $*"; found=$((found + 1)); }
step() { echo "== $* $(date +%T)"; }

step "1. every recipe and build script, read for $OLD"
scan() { # scan <label> <path>...: text files that write the old root
	local f
	while IFS= read -r f; do hit "$1: $f"; done < <(grep -rlI --exclude-dir=src --exclude-dir=pkg --exclude-dir=.git -- "$OLD" "${@:2}" 2>/dev/null)
}
recipes=()
for d in "$B"/*/; do [ -f "$d/PKGBUILD" ] && recipes+=("$d"); done
[ ${#recipes[@]} -gt 0 ] || { echo "no recipe in $B" >&2; exit 2; }
scan "the base's build scripts" "$B/pack.sh" "$B/release.sh" "$B/repo.sh" "$B/layout.sh" "$B/makepkg"
scan "the base's recipes" "${recipes[@]}"
scan "the compat library" "$COMPAT_SRC"
scan "the seed's build scripts" "$S/seed.sh" "$S/each.sh" "$S/termux-packages/scripts" "$S/termux-packages/build-package.sh" "$S/termux-packages/ndk-patches"
scan "the seed's recipes" "$S/termux-packages/packages"
scan "the installer's sources" "$here/installer"
echo "   ${#recipes[@]} base recipes, the seed's $(ls -d "$S"/termux-packages/packages/*/ | wc -l) recipes read"

step "2. the base built for ROOT=$NEW"
base=(filesystem andrux openssh pacman busybox)
rm -rf "$B/pkgs/guard-$A" "$B/work/guard-$A"
NDK=$NDK PROJECT=$here COMPAT_SRC=$COMPAT_SRC nice -n 19 "$B/pack.sh" "$G" "$A" "${base[@]}" > "$T/pack.log" 2>&1 || {
	tail -30 "$T/pack.log"; echo "the base did not build for $NEW: the guard can not pass"; exit 1; }
P=$B/pkgs/guard-$A

step "3. each package's names and contents, read for $OLD"
for n in "${base[@]}"; do
	f=$(ls "$P"/$n-[0-9]*-"$A".pkg.tar.zst 2>/dev/null)
	[ "$(printf '%s\n' "$f" | grep -c .)" = 1 ] || { hit "not one $n package in $P"; continue; }
	x=$T/x-$n; mkdir "$x" && bsdtar -xf "$f" -C "$x" || { hit "$n: not extracted"; continue; }
	bsdtar -tf "$f" | grep -F -- "${OLD#/}/" | head -3 | while IFS= read -r p; do echo "FOUND: $n: a path in the package: $p"; done
	[ -z "$(bsdtar -tf "$f" | grep -F -- "${OLD#/}/" | head -1)" ] || found=$((found + 1))
	while IFS= read -r p; do hit "$n: in ${p#"$x"/}"; done < <(grep -rlaF -- "$OLD" "$x")
	c=$(grep -rlaF -- "$NEW" "$x" | wc -l)
	echo "   $n: $(find "$x" -type f | wc -l) files, $c of them naming $NEW"
done

step "4. the installer made from them, read for $OLD"
R=$T/release/$A; mkdir -p "$R" && cp "$P"/*.pkg.tar.zst "$R/" || exit 2
LAYOUT=$G; export LAYOUT; . "$B/layout.sh" || exit 2
t=$T/pacman-x; mkdir "$t" && bsdtar -xf "$P"/pacman-[0-9]*-"$A".pkg.tar.zst -C "$t" "$_R/$_BINDIR/pacman" "$_R/$_SYSCONFDIR/pacman.conf" || exit 2
install -m 755 "$t/$_R/$_BINDIR/pacman" "$R/pacman" && grep -vE '^(DownloadUser|HoldPkg)\b' "$t/$_R/$_SYSCONFDIR/pacman.conf" > "$R/bootstrap.conf" || exit 2
(cd "$R" && sha256sum * > SHA256SUMS) || exit 2
LAYOUT=$G RELEASE=$T/release python3 -I -B "$here/installer/lines.py" script "$here/installer/install.tmpl" "$here/installer/install.values" "$here/installer/install.sh.in" > "$T/install" 2> "$T/lines.err" || {
	cat "$T/lines.err"; hit "the installer could not be made for $NEW"; }
grep -naF -- "$OLD" "$T/install" | head -5 | while IFS= read -r l; do echo "FOUND: the installer, line ${l%%:*}"; done
[ "$(grep -caF -- "$OLD" "$T/install")" = 0 ] || found=$((found + 1))
grep -naF -- "$OLD" "$R/bootstrap.conf" | head -3 | while IFS= read -r l; do echo "FOUND: bootstrap.conf: $l"; done
[ "$(grep -caF -- "$OLD" "$R/bootstrap.conf")" = 0 ] || found=$((found + 1))
echo "   the installer: $(grep -caF -- "$NEW" "$T/install") lines naming $NEW"

if [ -n "${GUARD_KEEP:-}" ]; then echo "kept: $T, $P, $B/work/guard-$A"; else rm -rf "$T" "$P" "$B/work/guard-$A"; fi
if [ "$found" = 0 ]; then echo "layout-guard: nothing of $OLD in any recipe or anything built for $NEW, $A, $(date '+%F %T')"; exit 0; fi
echo "layout-guard: $found places hold $OLD, $A, $(date '+%F %T'): the release can not ship"; exit 1
