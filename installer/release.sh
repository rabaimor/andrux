#!/bin/sh
# release.sh: the installer's release folder from an apk repository, a
# folder a processor in OUT, each the base's packages with every dependency
# apk resolves for them, its signed APKINDEX.tar.gz and three static programs,
# each taken out of its own package: apk; busybox, for what an older
# Android's own tools lack; and bionicbox, which tries the phone first; OUT/keys the public key it is signed
# with, which the installer puts in the root before the first package.
#
# usage: release.sh REPO KEY OUT ARCH[,ARCH...] PACKAGE... | all
#   REPO     the repository, a folder a processor, as abuild makes it
#   KEY      the private key that signs the index, its .pub beside it
#   OUT      the release folder, made anew; never REPO
#   ARCH     aarch64, armv7 or x86_64, apk's names
#   PACKAGE  the base by name, as the installer puts it in; all, alone, takes
#            every package of REPO with its index as it is, signed with KEY
# From PATH: apk, and abuild-sign, with CBUILD set for it. Holds no path of
# its own.
set -u
die() { echo "release.sh: $*" >&2; exit 1; }
[ $# -ge 5 ] || die "usage: release.sh REPO KEY OUT ARCH[,ARCH...] PACKAGE..."
REPO=$1 KEY=$2 OUT=$3 ARCHES=$4
shift 4
[ -d "$REPO" ] || die "$REPO: no repository"
[ -r "$KEY" ] && [ -r "$KEY.pub" ] || die "$KEY: no key, or no $KEY.pub beside it"
command -v apk > /dev/null && command -v abuild-sign > /dev/null || die "apk and abuild-sign must be on PATH"
[ -n "${CBUILD-}" ] || die "CBUILD unset: abuild-sign reads it"
REPO=$(cd "$REPO" && pwd -P) || exit 1
case $OUT in /*) ;; *) OUT=$(pwd -P)/$OUT ;; esac
case $OUT/ in "$REPO"/*) die "$OUT: inside the repository" ;; esac
# the key's public half under its own name, as apk finds keys by the name
# an index's signature carries
kd=$(mktemp -d) || exit 1
trap 'rm -rf "$kd"' EXIT
cp "$KEY.pub" "$kd/${KEY##*/}.pub" || exit 1
rm -rf "$OUT" && mkdir -p "$OUT/keys" && cp "$kd/${KEY##*/}.pub" "$OUT/keys/" || exit 1
for a in $(echo "$ARCHES" | tr , ' '); do
	o=$OUT/$a
	mkdir "$o" || exit 1
	if [ "$*" = all ]; then
		cp --reflink=auto "$REPO/$a"/*.apk "$REPO/$a/APKINDEX.tar.gz" "$o"/ || die "$a: the repository could not be copied"
		tar -tzf "$o/APKINDEX.tar.gz" 2> /dev/null | grep -qx ".SIGN.RSA.${KEY##*/}.pub" || die "$a: the repository's index is not signed with ${KEY##*/}"
	else
	# the base and every dependency, by apk's own resolver, each package's
	# signature checked against the key
	apk fetch --arch "$a" --repositories-file /dev/null --no-cache -X "$REPO" --keys-dir "$kd" -R -o "$o" "$@" > /dev/null || die "$a: apk could not fetch the base"
	# apk 3 ends with 0 even when it knows no such package
	ls "$o"/*.apk > /dev/null 2>&1 || die "$a: apk fetched nothing, its words above"
	# the index as abuild makes it, noarch packages filed under the
	# processor, then signed
	(cd "$o" && apk index --keys-dir "$kd" --rewrite-arch "$a" -o APKINDEX.tar.gz $(ls *.apk) > /dev/null) || die "$a: no index"
	(cd "$o" && abuild-sign -k "$KEY" -p "${KEY##*/}.pub" APKINDEX.tar.gz > /dev/null) || die "$a: the index not signed"
	fi
	# the static apk that puts the base in and the installer's busybox, each
	# from its own package, wherever its layout has programs; the newest, where
	# a repository that was updated holds more than one
	for p in apk-tools/apk busybox/busybox bionicbox/bionicbox; do
		t=$(mktemp -d) || exit 1
		f=$(ls "$o"/${p%/*}-[0-9]*.apk 2> /dev/null | sort -V | tail -n 1)
		# the folder of tools that builds on the phone holds no bionicbox
		[ -n "$f" ] || [ "$p" != bionicbox/bionicbox ] || { rm -rf "$t"; continue; }
		tar -xzf "$f" -C "$t" 2> /dev/null
		f=$(find "$t" -type f -name "${p#*/}" -perm -100)
		[ -f "$f" ] || die "$a: no program ${p#*/} in ${p%/*}"
		install -m 755 "$f" "$o/${p#*/}" && rm -rf "$t" || exit 1
	done
done
(cd "$OUT" && find . -type f ! -name SHA256SUMS | sed 's|^\./||' | sort | xargs sha256sum > SHA256SUMS) && ls -lR "$OUT"
