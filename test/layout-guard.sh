#!/bin/bash
# layout-guard.sh: no path of the default layout in anything built, the
# release's guard: AGENTS.md's "no hardcoded paths in build scripts; built
# binaries carry their system's paths compiled in". The base, with every
# package it needs and every one those are built against, is built for a
# second layout, ROOT=/data/other, and what comes out, each package's names
# and contents and the installer made of them, must hold no /data/sysroot; no
# recipe, build script or source of ours may write it either; tree/ alone
# does, for a reader, and is held to it as built, since baselayout's recipe
# puts the layout's root there. The release ships only once this passes.
#
#   COMPAT_SRC= RUST= bash test/layout-guard.sh APORTS BUILDER [ARCH]
#
# APORTS is the recipes' repository, main/ and builder/, taken as its last
# commit has it into a copy, since a recipe renders its scripts beside itself.
# BUILDER is a builder those scripts made, whose host/, toolchain/ and
# sources/ serve here and stay as they are; the guard's own is made beside it,
# on the same disk, and goes at the end. ARCH is armv7 unless named: paths do
# not differ by processor, and so the one built least is built whole before
# each release. From the environment: COMPAT_SRC and what else
# builder/build.sh reads on this machine; RUST, the folder of rustup-home/ and
# cargo-home/; GUARD_OUT, a folder to be made for the release that comes out,
# its installer with it, to try on a phone beside the default's; GUARD_KEEP,
# set, leaves the guard's builder there. Exit 0 only when nothing is found.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
[ $# -ge 2 ] && [ -r "$1/builder/config.sh" ] && [ -d "$2/toolchain/bin" ] && [ -x "$2/host/bin/abuild" ] || {
	echo "usage: COMPAT_SRC= RUST= bash test/layout-guard.sh APORTS BUILDER [ARCH]" >&2; exit 2; }
P=$(cd "$1" && pwd); B=$(cd "$2" && pwd); A=${3:-armv7}
: "${COMPAT_SRC:?COMPAT_SRC, the source of the compat library}" "${RUST:?RUST, the folder of rustup-home and cargo-home}"
[ ! -e "${GUARD_OUT:-/nonexistent}" ] || { echo "$GUARD_OUT is there already: name a new folder" >&2; exit 2; }
OLD=$(sed -n 's/^ROOT=//p' "$here/default.layout")
NEW=/data/other
[ -n "$OLD" ] && [ "$OLD" != "$NEW" ] || { echo "default.layout names no ROOT, or $NEW itself" >&2; exit 2; }
# the base and what it is built against, pkgconf among it, which abuild makes
# every -dev package need; one missing here is one release.sh can't find
# below, and says so
base="android-system bionic-dev libbionic-compat libc++ pkgconf zlib openssl ca-certificates apk-tools baselayout busybox bionicbox dinit opentmpfiles base"
G=$(mktemp -d "${B%/*}/layout-guard.XXXXXX") || exit 2
over() { if [ -n "${GUARD_KEEP:-}" ]; then echo "kept: $G"; else chmod -R u+w "$G" 2>/dev/null; rm -rf "$G"; fi; }
trap over EXIT
found=0
hit() { echo "FOUND: $*"; found=$((found + 1)); }
step() { echo "== $* $(date +%T)"; }

step "1. every recipe, build script and source of ours, read for $OLD"
mkdir "$G/aports" && git -C "$P" archive HEAD main builder | tar -x -C "$G/aports" || exit 2
# a line that is all comment writes no path
scan() { # scan LABEL FOLDER...
	local l
	while IFS= read -r l; do hit "$1: ${l#"$G/aports/"}"; done < <(grep -rnIF -- "$OLD" "${@:2}" 2>/dev/null | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(#|//|/?\*)' | cut -c1-200)
}
scan "the recipes" "$G/aports/main"
scan "the builder" "$G/aports/builder"
scan "ours" "$here/bionicbox" "$here/libbionic-compat" "$here/installer"
echo "   $(ls -d "$G"/aports/main/*/ | wc -l) recipes read"

step "2. a builder for ROOT=$NEW, $A"
{ echo "ROOT=$NEW"; grep -v '^ROOT=' "$here/default.layout"; } > "$G/guard.layout"
ln -s "$(readlink -f "$B/host")" "$G/host" && ln -s "$(readlink -f "$B/sources")" "$G/sources" || exit 2
# the toolchain by hard links, its targets' own configs, which name a sysroot, left out
cp -al "$(readlink -f "$B/toolchain")" "$G/toolchain" && rm -f "$G"/toolchain/bin/*.cfg || exit 2
# its headers name the root too, as paths.h does: each of those made anew for
# this layout, the link to the builder's own file left alone
grep -rlF -- "$OLD" "$G/toolchain/sysroot/usr/include" | while IFS= read -r f; do sed "s#$OLD#$NEW#g" "$f" > "$f.new" && mv -f "$f.new" "$f"; done
LAYOUT=$G/guard.layout API=${API:-24} sh "$G/aports/builder/config.sh" "$A" "$G" > "$G/config.log" 2>&1 || { tail -5 "$G/config.log"; echo "no builder for $NEW: the guard can not pass"; exit 1; }

step "3. the base built for it, $(echo $base | wc -w) recipes"
# the NDK a recipe reads is the builder's own toolchain, as everywhere
(. "$G/env-$A.sh" && export CARCH=$A PROJECT=$here LOGS=$G/logs NDK=$G/toolchain && mkdir -p "$LOGS" &&
	exec nice -n 19 python3 -I "$G/aports/builder/build-all.py" "$G/aports/main" -j "${GUARD_JOBS:-2}" $base) > "$G/build.log" 2>&1 || {
	tail -20 "$G/build.log"; echo "the base did not build for $NEW: the guard can not pass"; exit 1; }

step "4. each package's names and contents, read for $OLD"
for f in "$G/repo/main/$A"/*.apk; do
	n=$(basename "$f" .apk); x=$G/x/$n
	mkdir -p "$x" && tar -xzf "$f" -C "$x" 2>/dev/null || { hit "$n: not extracted"; continue; }
	chmod -R u+r "$x" # a program only root runs is unreadable to others, and to its owner here
	while IFS= read -r p; do hit "$n: a path in the package: $p"; done < <(tar -tzf "$f" 2>/dev/null | grep -F -- "${OLD#/}/" | head -3)
	while IFS= read -r p; do hit "$n: in ${p#"$x"/}"; done < <(grep -rlaF -- "$OLD" "$x")
	echo "   $n: $(find "$x" -type f | wc -l) files, $(grep -rlaF -- "$NEW" "$x" | wc -l) of them naming $NEW"
	chmod -R u+w "$x"; rm -rf "$x"
done

step "5. the release and its installer, read for $OLD"
R=$G/release
PATH=$G/host/bin:$PATH CBUILD=$(sed -n 's/^CBUILD=//p' "$G/abuild-$A/abuild.conf") sh "$here/installer/release.sh" "$G/repo/main" "$G/trial-key/trial.rsa" "$R" "$A" base > "$G/release.log" 2>&1 || {
	tail -5 "$G/release.log"; echo "no release of the base for $NEW: the guard can not pass"; exit 1; }
LAYOUT=$G/guard.layout RELEASE=$R python3 -I -B "$here/installer/lines.py" script "$here/installer/install.tmpl" "$here/installer/install.values" "$here/installer/install.sh.in" > "$R/install" 2> "$G/lines.err" || {
	tail -5 "$G/lines.err"; hit "the installer could not be made for $NEW"; }
while IFS= read -r l; do hit "the installer, line ${l%%:*}"; done < <(grep -naF -- "$OLD" "$R/install" | head -5)
echo "   the installer: $(grep -caF -- "$NEW" "$R/install") lines naming $NEW"
[ -z "${GUARD_OUT:-}" ] || { cp -r "$R" "$GUARD_OUT" && echo "   the release: $GUARD_OUT"; }

# the static programs that start everything, on the kernels of Android 7 to 9
# too, which only this machine's own processor can show
if [ "$A" = x86_64 ]; then
	step "6. the base's static programs on older kernels"
	mkdir "$G/old" && for f in "$R/$A"/dinit-[0-9]*.apk "$R/$A"/bionicbox-*.apk; do tar -xzf "$f" -C "$G/old" 2>/dev/null; done
	d=$(find "$G/old" -type f -name dinit -perm -100) i=$(find "$G/old" -name initrc -path '*bin/*')
	[ -x "$d" ] && [ -x "$i" ] || hit "no dinit or no initrc in the release's packages: no old kernel tried"
	NDK=$G/toolchain bash "$here/test/old-kernel.sh" "$R/$A/busybox true" "$R/$A/apk --version" "$d --version" "$i --help" > "$G/old.log" 2>&1 || hit "a kernel of an older Android: $(grep -m 3 FAIL "$G/old.log" | cut -c1-200)"
	echo "   $(tail -1 "$G/old.log")"
fi

if [ "$found" = 0 ]; then echo "layout-guard: nothing of $OLD in any recipe or anything built for $NEW, $A, $(date '+%F %T')"; exit 0; fi
echo "layout-guard: $found places hold $OLD, $A, $(date '+%F %T'): the release can not ship"; exit 1
