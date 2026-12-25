#!/usr/bin/env bash
# Builds rabbit-ears for each server release named, and rabbit-ears-ffmpeg,
# for amd64 and arm64, into build/debs/. Downloads are checked against their
# published SHA-256 and kept in build/cache/.
#
# A package's Debian revision counts the commits that touched its
# packages/<name>/ folder, so a packaging change always ships as a new
# version. Its file times are a fixed instant, so rebuilding a version yields
# the same bytes.
#
# Usage: build-debs.sh <server version>...
set -euo pipefail
cd "$(dirname "$0")/.."

ARCHES=(amd64 arm64)
OUT=build/debs
CACHE=build/cache
NFPM="${NFPM:-nfpm}"

die() { echo "error: $*" >&2; exit 1; }

[ "$#" -gt 0 ] || die "usage: build-debs.sh <server version>..."
[ "$(git rev-parse --is-shallow-repository)" = false ] ||
    die "a shallow clone cannot count commits; fetch the full history"

# fetch <url> <file>: downloads url to file unless it is there.
fetch() {
    [ -s "$2" ] && return
    curl -fsSL --retry 3 --max-time 600 -o "$2.part" "$1"
    mv "$2.part" "$2"
}

# check <file> <sha256>
check() {
    echo "$2  $1" | sha256sum --check --quiet - || die "$1 does not match its SHA-256"
}

# revision <package>
revision() { git rev-list --count HEAD -- "packages/$1"; }

# package <package> <arch> <version> <release> <mtime> <src>: fills in
# packages/<package>/nfpm.yaml's ${...}, which nfpm leaves alone in some
# fields, and runs nfpm on it.
package() {
    ARCH="$2" VERSION="$3" RELEASE="$4" MTIME="$5" SRC="$6" PKG="$PWD/packages/$1" \
        perl -pe 's/\$\{(\w+)\}/$ENV{$1} \/\/ die "$1 is not set\n"/ge' "packages/$1/nfpm.yaml" > "$work/nfpm.yaml"
    "$NFPM" package --config "$work/nfpm.yaml" --packager deb --target "$OUT/"
}

rm -rf "$OUT"
mkdir -p "$OUT" "$CACHE"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

release="$(revision rabbit-ears)"
for version in "$@"; do
    base="https://github.com/rabbitears-media/server/releases/download/v$version"
    fetch "$base/SHA256SUMS" "$CACHE/SHA256SUMS-$version"
    # The release's own time, so the package is the same whenever it is built.
    mtime="$(gh api "repos/rabbitears-media/server/releases/tags/v$version" -q .published_at)"
    for arch in "${ARCHES[@]}"; do
        name="rabbit-ears-server-v$version-linux-$arch"
        fetch "$base/$name.tar.gz" "$CACHE/$name.tar.gz"
        sum="$(awk -v f="$name.tar.gz" '$2 == f { print $1 }' "$CACHE/SHA256SUMS-$version")"
        [ -n "$sum" ] || die "SHA256SUMS of v$version does not list $name.tar.gz"
        check "$CACHE/$name.tar.gz" "$sum"
        tar -xzf "$CACHE/$name.tar.gz" -C "$work"
        package rabbit-ears "$arch" "$version" "$release" "$mtime" "$work/$name"
    done
done

# shellcheck source-path=SCRIPTDIR/..
. packages/rabbit-ears-ffmpeg/upstream.env
release="$(revision rabbit-ears-ffmpeg)"
mtime="$(git log -1 --format=%cI -- packages/rabbit-ears-ffmpeg)"
export COPYRIGHT="$work/ffmpeg-copyright"
sed "s/@VERSION@/$FFMPEG_VERSION/g" packages/rabbit-ears-ffmpeg/copyright.in > "$COPYRIGHT"
for arch in "${ARCHES[@]}"; do
    case "$arch" in amd64) upstream=linux64 ;; arm64) upstream=linuxarm64 ;; esac
    file="$CACHE/jellyfin-ffmpeg_${FFMPEG_VERSION}_portable_$upstream-gpl.tar.xz"
    fetch "https://github.com/jellyfin/jellyfin-ffmpeg/releases/download/v$FFMPEG_VERSION/${file##*/}" "$file"
    sumvar="FFMPEG_SHA256_$arch"
    check "$file" "${!sumvar}"
    mkdir -p "$work/ffmpeg-$arch"
    tar -xJf "$file" -C "$work/ffmpeg-$arch"
    package rabbit-ears-ffmpeg "$arch" "$FFMPEG_VERSION" "$release" "$mtime" "$work/ffmpeg-$arch"
done

ls -l "$OUT"
