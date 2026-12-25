#!/usr/bin/env bash
# Installs nfpm <version> for this machine into <dir>, checked against the
# release's checksums.
#
# Usage: install-nfpm.sh <version> <dir>
set -euo pipefail
version="${1:?usage: install-nfpm.sh <version> <dir>}"
dir="${2:?usage: install-nfpm.sh <version> <dir>}"

if [ -x "$dir/nfpm" ] && [ "$("$dir/nfpm" --version 2>&1 | awk '/^GitVersion:/ { print $2 }')" = "$version" ]; then
    exit 0
fi
case "$(uname -s)_$(uname -m)" in
    Linux_x86_64) asset=Linux_x86_64 ;;
    Linux_aarch64 | Linux_arm64) asset=Linux_arm64 ;;
    Darwin_arm64) asset=Darwin_arm64 ;;
    *) echo "error: no nfpm build for $(uname -sm)" >&2; exit 1 ;;
esac
file="nfpm_${version}_$asset.tar.gz"
base="https://github.com/goreleaser/nfpm/releases/download/v$version"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 --max-time 300 -o "$tmp/$file" "$base/$file"
curl -fsSL --retry 3 --max-time 60 -o "$tmp/checksums.txt" "$base/checksums.txt"
(cd "$tmp" && grep " $file\$" checksums.txt | sha256sum --check --quiet -)
mkdir -p "$dir"
tar -xzf "$tmp/$file" -C "$dir" nfpm
