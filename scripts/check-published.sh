#!/usr/bin/env bash
# Fails when build/site/ would publish a file under a name the live
# repository at <url> already serves with other bytes: apt holds a version's
# hash, so changed bytes under one name break every client that has the old
# index. A repository not yet published (404) passes; any other failure to
# read it fails.
#
# Usage: check-published.sh <url>
set -euo pipefail
cd "$(dirname "$0")/.."
url="${1:?usage: check-published.sh <url>}"

die() { echo "error: $*" >&2; exit 1; }

# hashes <Packages file>: "<Filename> <SHA256>" lines.
hashes() { awk '/^Filename: / { f = $2 } /^SHA256: / { print f, $2 }' "$1"; }

compgen -G "build/site/dists/stable/main/binary-*/Packages" >/dev/null || die "build/site/ holds no Packages; run make site"

status=0
for packages in build/site/dists/stable/main/binary-*/Packages; do
    live="$(mktemp)"
    code="$(curl -sSL --max-time 60 -o "$live" -w '%{http_code}' "$url/${packages#build/site/}" || true)"
    if [ "$code" = 404 ]; then
        echo "$url has no ${packages#build/site/}; nothing to compare"
        rm -f "$live"
        continue
    fi
    [ "$code" = 200 ] || die "$url/${packages#build/site/} answered HTTP $code"
    while read -r file sum; do
        old="$(awk -v f="$file" '$1 == f { print $2 }' <(hashes "$live"))"
        if [ -n "$old" ] && [ "$old" != "$sum" ]; then
            echo "error: $file is published as $old and rebuilt as $sum" >&2
            status=1
        fi
    done < <(hashes "$packages")
    rm -f "$live"
done
exit "$status"
