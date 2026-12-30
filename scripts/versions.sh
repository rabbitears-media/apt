#!/usr/bin/env bash
# Prints the newest <count> published server releases whose Linux archives
# and checksums are all uploaded, as versions, oldest first. Only vX.Y.Z tags
# count: the version reaches make, the release workflow's shell and the
# Debian version unquoted.
#
# Usage: versions.sh <count>
set -euo pipefail
count="${1:?usage: versions.sh <count>}"
# shellcheck disable=SC2016 # jq's $a, not the shell's
gh api 'repos/rabbitears-media/server/releases?per_page=50' --jq '
    [.[] | select((.draft or .prerelease) | not)
         | select(.tag_name | test("^v[0-9]+\\.[0-9]+\\.[0-9]+$"))
         | select([.assets[].name] as $a
             | all("-linux-amd64.tar.gz", "-linux-arm64.tar.gz"; . as $s | any($a[]; endswith($s)))
               and any($a[]; . == "SHA256SUMS"))
         | .tag_name | ltrimstr("v")]
    | .[:'"$count"'] | .[]' | sort -V
