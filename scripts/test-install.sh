#!/usr/bin/env bash
# Runs scripts/install-checks.sh in a fresh container of each image named,
# against build/site/ or, with LIVE=1, the published repository.
#
# Usage: test-install.sh <image>...
set -euo pipefail
cd "$(dirname "$0")/.."

URL=https://rabbitears-media.github.io/apt

[ "$#" -gt 0 ] || { echo "usage: test-install.sh <image>..." >&2; exit 1; }
# --init: a bash PID 1 ignores the SIGTERM timeout passes through docker run.
for image in "$@"; do
    printf '\n######## %s\n' "$image"
    if [ "${LIVE:-0}" = 1 ]; then
        timeout 900 docker run --rm --init -v "$PWD/scripts:/scripts:ro" \
            -e REPO="$URL" -e UPGRADE="${UPGRADE:-0}" \
            "$image" bash /scripts/install-checks.sh
    else
        timeout 900 docker run --rm --init -v "$PWD/scripts:/scripts:ro" -v "$PWD/build/site:/repo:ro" \
            -e REPO=file:/repo -e KEY=/repo/rabbit-ears.asc -e UPGRADE="${UPGRADE:-0}" \
            "$image" bash /scripts/install-checks.sh
    fi
done
