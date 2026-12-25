#!/usr/bin/env bash
# Lays out build/site/, the apt repository GitHub Pages serves: the packages
# in build/debs/ under pool/, the one suite `stable` with component `main`
# under dists/, signed by the key SIGNING_KEY holds, beside site/'s files and
# the public key as rabbit-ears.asc.
#
# SIGNING_KEY: an ASCII-armored secret key, the only key used.
# SIGNING_FINGERPRINT: when set, the fingerprint SIGNING_KEY must have.
# STATE: when set, written to build/site/state.
set -euo pipefail
cd "$(dirname "$0")/.."

ARCHES=(amd64 arm64)
SITE=build/site
SUITE=dists/stable

die() { echo "error: $*" >&2; exit 1; }

[ -n "${SIGNING_KEY:-}" ] || die "SIGNING_KEY is not set"
compgen -G "build/debs/*.deb" >/dev/null || die "build/debs/ holds no packages; run make build"

GNUPGHOME="$(mktemp -d)"
export GNUPGHOME
trap 'gpgconf --kill all >/dev/null 2>&1 || true; rm -rf "$GNUPGHOME"' EXIT
printf '%s\n' "$SIGNING_KEY" | gpg --batch --quiet --import
fingerprint="$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1 == "fpr" { print $10; exit }')"
[ -n "$fingerprint" ] || die "SIGNING_KEY holds no secret key"
if [ -n "${SIGNING_FINGERPRINT:-}" ] && [ "$fingerprint" != "$SIGNING_FINGERPRINT" ]; then
    die "SIGNING_KEY is $fingerprint, not $SIGNING_FINGERPRINT"
fi

rm -rf "$SITE"
mkdir -p "$SITE"
cp -R site/. "$SITE/"
for deb in build/debs/*.deb; do
    name="$(dpkg-deb --field "$deb" Package)"
    mkdir -p "$SITE/pool/main/${name:0:1}/$name"
    cp "$deb" "$SITE/pool/main/${name:0:1}/$name/"
done

cd "$SITE"
for arch in "${ARCHES[@]}"; do
    dir="$SUITE/main/binary-$arch"
    mkdir -p "$dir"
    apt-ftparchive --arch "$arch" packages pool > "$dir/Packages"
    gzip -9n --keep "$dir/Packages"
done
apt-ftparchive \
    -o APT::FTPArchive::Release::Origin="Rabbit Ears" \
    -o APT::FTPArchive::Release::Label="Rabbit Ears" \
    -o APT::FTPArchive::Release::Suite=stable \
    -o APT::FTPArchive::Release::Codename=stable \
    -o APT::FTPArchive::Release::Architectures="${ARCHES[*]}" \
    -o APT::FTPArchive::Release::Components=main \
    -o APT::FTPArchive::Release::Description="Rabbit Ears media server" \
    release "$SUITE" > Release
mv Release "$SUITE/Release"
gpg --batch --yes --local-user "$fingerprint" --digest-algo SHA512 --clearsign -o "$SUITE/InRelease" "$SUITE/Release"
gpg --batch --yes --local-user "$fingerprint" --digest-algo SHA512 --armor --detach-sign -o "$SUITE/Release.gpg" "$SUITE/Release"
gpg --batch --armor --export "$fingerprint" > rabbit-ears.asc
if [ -n "${STATE:-}" ]; then
    printf '%s\n' "$STATE" > state
fi
echo "built $SITE signed by $fingerprint"
