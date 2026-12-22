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
# with no default: NDK, the NDK r30's folder, and RUST_TOOLS, the folder that
# holds rustup-home and cargo-home, the pinned Rust in them. COMPAT_SRC, the
# compat library's sources, is ../libbionic-compat unless named.
# Out: $OUT/<target>/bionicbox, OUT=/tmp/bionicbox-out without it, and beside
# it bionicbox.links, a line for each link a package makes to it, as
# busybox's build writes busybox.links; cargo's own work in
# /tmp/bionicbox-target, never in the synced tree.
set -eu
here=$(cd "$(dirname "$0")" && pwd -P)
[ -d "${NDK:-}/toolchains/llvm/prebuilt/linux-x86_64" ] || { echo "build.sh: set NDK, the NDK r30's folder" >&2; exit 2; }
[ -d "${RUST_TOOLS:-}/rustup-home" ] || { echo "build.sh: set RUST_TOOLS, the folder that holds rustup-home and cargo-home" >&2; exit 2; }
T=$RUST_TOOLS
N=$NDK/toolchains/llvm/prebuilt/linux-x86_64
export RUSTUP_HOME=$T/rustup-home CARGO_HOME=$T/cargo-home RUSTUP_AUTO_INSTALL=0
RT=$RUSTUP_HOME/toolchains/1.100.0-x86_64-unknown-linux-gnu
export PATH=$RT/bin:/usr/bin
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-/tmp/bionicbox-target}
OUT=${OUT:-/tmp/bionicbox-out}
RTB=$N/lib/clang/21/lib/linux
API=24
LAYOUT=${LAYOUT:-$here/../default.layout}
# the layout's values, each checked: ROOT a full path, the rest folders under it
for k in ROOT BINDIR LIBDIR SYSCONFDIR LOCALSTATEDIR RUNSTATEDIR TEMPDIR LOCALDIR; do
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
	armv7*) ct=armv7a-linux-androideabi; lt=arm-linux-androideabi; b=arm ;;
	aarch64*) ct=$t; lt=$t; b=aarch64 ;;
	x86_64*) ct=$t; lt=$t; b=x86_64 ;;
	*) echo "build.sh: no target $t" >&2; exit 2 ;;
	esac
	loc=$CARGO_TARGET_DIR/libc-loc/$t
	mkdir -p "$loc"
	# beside libc.so in its level's folder, as the packages' builder has it, or
	# in the folder above, as the NDK does
	a=$N/sysroot/usr/lib/$lt/$API/libc.a; [ -f "$a" ] || a=$N/sysroot/usr/lib/$lt/libc.a
	[ -f "$loc/libc.a" ] || "$N/bin/llvm-objcopy" --localize-symbol=rust_eh_personality "$a" "$loc/libc.a"
	"$N/bin/clang" --no-default-config "--target=$ct$API" -S -o "$loc/numbers.s" "$here/numbers.c"
	sed -n 's/^[[:space:]]*\.ascii[[:space:]]*"->\(.*\)"$/\1/p' "$loc/numbers.s" > "$loc/numbers.new"
	# the same list keeps its file, so cargo builds nothing anew for it
	cmp -s "$loc/numbers.new" "$loc/numbers.rs" || cp "$loc/numbers.new" "$loc/numbers.rs"
	export "BBX_NUMBERS=$loc/numbers.rs"
	TU=$(echo "$t" | tr 'a-z-' 'A-Z_')
	eval "export CARGO_TARGET_${TU}_LINKER=$N/bin/clang"
	# what r30's libc.a asks of the kernel and one before 4.14 has not: the
	# compat library's file for it, the one thing of that library in here
	"$N/bin/clang" --no-default-config "--target=$ct$API" -Os -DBIONIC_COMPAT_STATIC -DBIONIC_COMPAT_SYSCONFDIR='""' \
		-c -o "$loc/kernel.o" "${COMPAT_SRC:-$here/../libbionic-compat}/kernel.c"
	# no config of the clang's own: a package builder's, read by the target's
	# name, adds its library and RUNPATH to every link, and this one is static
	eval "export CARGO_TARGET_${TU}_RUSTFLAGS='-C target-feature=+crt-static -C link-arg=--no-default-config -C link-arg=--target=$ct$API -L $loc -C link-arg=$loc/kernel.o -C link-arg=-Wl,--wrap=madvise,--wrap=renameat2 -C link-arg=$RTB/libclang_rt.builtins-$b-android.a'"
	(cd "$here" && cargo build --offline --release --target "$t" $feat)
	mkdir -p "$OUT/$t"
	cp "$CARGO_TARGET_DIR/$t/release/bionicbox" "$OUT/$t/bionicbox"
	# the names of main.rs's table, the one place they are written; that the
	# program lists the same is test/kernel-rig.sh's case 28
	sed -n 's/^    ("\([^"]*\)", .*),$/\1/p' "$here/src/main.rs" > "$OUT/$t/bionicbox.links"
	[ -s "$OUT/$t/bionicbox.links" ] || { echo "build.sh: no command read from src/main.rs's table" >&2; exit 2; }
	# static, by its own headers: a program with a dynamic section crashes at start
	if "$N/bin/llvm-readelf" -S "$OUT/$t/bionicbox" | grep -q ' \.dynamic '; then echo "build.sh: $OUT/$t/bionicbox has a dynamic section, and it must be static" >&2; exit 2; fi
	echo "built: $OUT/$t/bionicbox"
done
