#!/bin/sh
# build.sh [--rig] [TARGET...]: bionicbox for each Android target, fully static
# against the NDK r30's libc.a, by the pinned Rust 1.100.0, as measured on
# 2026-12-16 04:47: libc.a's own rust_eh_personality made local in a copy,
# compiler-rt's builtins added. Targets: aarch64-linux-android,
# armv7-linux-androideabi, x86_64-linux-android; all three without one.
# --rig builds the rigs' build, feature rig; --kfault the kernel rig's,
# feature kfault. LAYOUT names another layout file. The kernel's and bionic's
# numbers come from the NDK's headers for each target: numbers.c, numbers.rs
# beside the target's libc.a. From the environment,
# with no default: NDK, the NDK r30's folder, or a toolchain's own, bin/clang
# in it, as the prefix of a phone that builds has it. RUST_TOOLS, the folder
# that holds rustup-home and cargo-home, the pinned Rust in them; without it
# the cargo on PATH, a phone's own. COMPAT_SRC, the
# compat library's sources, is ../libbionic-compat unless named.
# Out: $OUT/<target>/bionicbox, OUT=/tmp/bionicbox-out without it, and beside
# it bionicbox.links, a line for each link a package makes to it, as
# busybox's build writes busybox.links; cargo's own work in
# /tmp/bionicbox-target, never in the synced tree.
set -eu
here=$(cd "$(dirname "$0")" && pwd -P)
N=${NDK:-}/toolchains/llvm/prebuilt/linux-x86_64
[ -x "$N/bin/clang" ] || N=${NDK:-}
[ -n "$N" ] && [ -x "$N/bin/clang" ] || { echo "build.sh: set NDK, the NDK r30's folder or a toolchain's" >&2; exit 2; }
# the C library's files: in the toolchain's sysroot, or beside its bin on a phone
if [ -d "$N/sysroot" ]; then sys= L=$N/sysroot/usr/lib; else sys=--sysroot=${N%/*} L=$N/lib; fi
# tool NAME: LLVM's of the toolchain, or the system's own
tool() { if [ -x "$N/bin/llvm-$1" ]; then echo "$N/bin/llvm-$1"; else command -v "$1"; fi; }
if [ -n "${RUST_TOOLS:-}" ]; then
	[ -d "$RUST_TOOLS/rustup-home" ] || { echo "build.sh: RUST_TOOLS holds no rustup-home" >&2; exit 2; }
	export RUSTUP_HOME=$RUST_TOOLS/rustup-home CARGO_HOME=$RUST_TOOLS/cargo-home RUSTUP_AUTO_INSTALL=0
	export PATH=$RUSTUP_HOME/toolchains/1.100.0-x86_64-unknown-linux-gnu/bin:/usr/bin
fi
command -v cargo > /dev/null || { echo "build.sh: no cargo: set RUST_TOOLS, the folder that holds rustup-home and cargo-home" >&2; exit 2; }
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-/tmp/bionicbox-target}
OUT=${OUT:-/tmp/bionicbox-out}
API=24
LAYOUT=${LAYOUT:-$here/../default.layout}
# the layout's values, each checked: ROOT a full path, the rest folders under it
for k in ROOT BINDIR SBINDIR LIBDIR SYSCONFDIR LOCALSTATEDIR RUNSTATEDIR TEMPDIR LOCALDIR; do
	v=$(sed -n "s/^$k=//p" "$LAYOUT" | tail -n 1)
	[ -n "$v" ] || { echo "build.sh: $LAYOUT sets no $k" >&2; exit 2; }
	case $v in *..*|*//*|*/|*[!A-Za-z0-9._/-]*) echo "build.sh: $k=$v holds a form a path can't" >&2; exit 2 ;; esac
	case $k:$v in ROOT:/*) ;; ROOT:*) echo "build.sh: ROOT is no full path" >&2; exit 2 ;; *:/*) echo "build.sh: $k is no folder under ROOT" >&2; exit 2 ;; esac
	export "BBX_$k=$v"
done
# AGENTS.md: a source file past 300 lines fails the build, any in the tree
sh "$here/../test/size-check.sh" || { echo "build.sh: nothing built" >&2; exit 2; }
feat=
case ${1-} in --rig) feat="--features rig"; shift ;; --kfault) feat="--features kfault"; shift ;; esac
[ $# -gt 0 ] || set -- aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
for t in "$@"; do
	case $t in
	armv7*) ct=armv7a-linux-androideabi; lt=arm-linux-androideabi ;;
	aarch64* | x86_64*) ct=$t; lt=$t ;;
	*) echo "build.sh: no target $t" >&2; exit 2 ;;
	esac
	loc=$CARGO_TARGET_DIR/libc-loc/$t
	mkdir -p "$loc"
	# beside libc.so in its level's folder, as the packages' builder has it, or
	# in the folder above, as the NDK does
	a=$L/$lt/$API/libc.a; [ -f "$a" ] || a=$L/$lt/libc.a
	[ -f "$loc/libc.a" ] || "$(tool objcopy)" --localize-symbol=rust_eh_personality "$a" "$loc/libc.a"
	# a phone's own Rust names the compat library in its standard library, as
	# every program of the packages does; an empty one here, found first, since
	# this program takes nothing of it, and one that did would not link
	[ -z "$sys" ] || [ -f "$loc/libbionic-compat.a" ] || "$(tool ar)" rcs "$loc/libbionic-compat.a"
	"$N/bin/clang" --no-default-config $sys "--target=$ct$API" -S -o "$loc/numbers.s" "$here/numbers.c"
	sed -n 's/^[[:space:]]*\.ascii[[:space:]]*"->\(.*\)"$/\1/p' "$loc/numbers.s" > "$loc/numbers.new"
	# the same list keeps its file, so cargo builds nothing anew for it
	cmp -s "$loc/numbers.new" "$loc/numbers.rs" || cp "$loc/numbers.new" "$loc/numbers.rs"
	export "BBX_NUMBERS=$loc/numbers.rs"
	TU=$(echo "$t" | tr 'a-z-' 'A-Z_')
	eval "export CARGO_TARGET_${TU}_LINKER=$N/bin/clang"
	# what r30's libc.a asks of the kernel and one before 4.14 has not: the
	# compat library's file for it, the one thing of that library in here
	"$N/bin/clang" --no-default-config $sys "--target=$ct$API" -Os -DBIONIC_COMPAT_STATIC -DBIONIC_COMPAT_SYSCONFDIR='""' \
		-c -o "$loc/kernel.o" "${COMPAT_SRC:-$here/../libbionic-compat}/kernel.c"
	# no config of the clang's own: a package builder's, read by the target's
	# name, adds its library and RUNPATH to every link, and this one is static
	rt=$("$N/bin/clang" --no-default-config "--target=$ct$API" -print-libgcc-file-name)
	eval "export CARGO_TARGET_${TU}_RUSTFLAGS='-C target-feature=+crt-static -C link-arg=--no-default-config ${sys:+-C link-arg=$sys} -C link-arg=--target=$ct$API -L $loc -C link-arg=$loc/kernel.o -C link-arg=-Wl,--wrap=madvise,--wrap=renameat2 -C link-arg=$rt'"
	(cd "$here" && cargo build --offline --release --target "$t" $feat)
	mkdir -p "$OUT/$t"
	cp "$CARGO_TARGET_DIR/$t/release/bionicbox" "$OUT/$t/bionicbox"
	# the names of main.rs's table, the one place they are written; that the
	# program lists the same is test/kernel-rig.sh's case 28
	sed -n 's/^    ("\([^"]*\)", .*),$/\1/p' "$here/src/main.rs" > "$OUT/$t/bionicbox.links"
	[ -s "$OUT/$t/bionicbox.links" ] || { echo "build.sh: no command read from src/main.rs's table" >&2; exit 2; }
	# static, by its own headers: a program with a dynamic section crashes at start
	if "$(tool readelf)" -S "$OUT/$t/bionicbox" | grep -q ' \.dynamic '; then echo "build.sh: $OUT/$t/bionicbox has a dynamic section, and it must be static" >&2; exit 2; fi
	echo "built: $OUT/$t/bionicbox"
done
