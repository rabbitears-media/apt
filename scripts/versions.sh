#!/usr/bin/env bash
# Prints the newest <count> published server releases that have Linux
# archives, as versions, oldest first.
#
# Usage: versions.sh <count>
set -euo pipefail
count="${1:?usage: versions.sh <count>}"
gh api 'repos/rabbitears-media/server/releases?per_page=50' --jq '
    [.[] | select((.draft or .prerelease) | not)
         | select(any(.assets[]; .name | endswith("-linux-amd64.tar.gz")))
         | .tag_name | ltrimstr("v")]
    | .[:'"$count"'] | .[]' | sort -V
