#!/usr/bin/env bash
# Writes a new throwaway secret key, ASCII-armored, to <file>, for signing a
# repository that only tests read.
#
# Usage: test-key.sh <file>
set -euo pipefail
file="${1:?usage: test-key.sh <file>}"

GNUPGHOME="$(mktemp -d)"
export GNUPGHOME
trap 'gpgconf --kill all >/dev/null 2>&1 || true; rm -rf "$GNUPGHOME"' EXIT
gpg --batch --quiet --passphrase '' --quick-gen-key "Rabbit Ears test key" ed25519 sign 1d
mkdir -p "$(dirname "$file")"
gpg --batch --armor --export-secret-keys > "$file"
