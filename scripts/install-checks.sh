#!/usr/bin/env bash
# Runs as root inside a fresh Debian or Ubuntu container, which has no
# running systemd: adds the apt repository at REPO, then installs, upgrades,
# removes and purges rabbit-ears, checking what each step leaves behind.
#
# REPO: the repository's URI (file:/repo, or the published https URL).
# KEY: the public key file of a repository mounted at /repo; for the
#   published repository, unset: the README's instructions fetch the key and
#   sources file instead.
# UPGRADE: 1 to install the oldest rabbit-ears first and upgrade from it.
set -euo pipefail

: "${REPO:?}" "${UPGRADE:=0}"
export DEBIAN_FRONTEND=noninteractive
step() { printf '\n== %s\n' "$*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

step "add the repository"
# A stalled mirror otherwise leaves apt-get silent until the container timeout.
printf 'Acquire::Retries "3";\nAcquire::http::Timeout "30";\n' > /etc/apt/apt.conf.d/99-ci
apt-get update -qq
apt-get install -y -qq --no-install-recommends ca-certificates curl >/dev/null
install -d -m 0755 /etc/apt/keyrings
if [ -n "${KEY:-}" ]; then
    cp "$KEY" /etc/apt/keyrings/rabbit-ears.asc
    sed "s|^URIs: .*|URIs: $REPO|" /repo/rabbit-ears.sources > /etc/apt/sources.list.d/rabbit-ears.sources
else
    # The README's commands, as written.
    curl -fsSL "$REPO/rabbit-ears.asc" | tee /etc/apt/keyrings/rabbit-ears.asc >/dev/null
    curl -fsSL "$REPO/rabbit-ears.sources" | tee /etc/apt/sources.list.d/rabbit-ears.sources >/dev/null
fi
apt-get update -qq 2>&1 | tee /tmp/update.log
! grep -E '^(W|E):' /tmp/update.log || fail "apt update warned"

versions="$(apt-cache madison rabbit-ears | awk '{ print $3 }' | sort -V)"
echo "rabbit-ears versions: $(echo "$versions" | tr '\n' ' ')"
newest="$(echo "$versions" | tail -1)"
if [ "$UPGRADE" = 1 ]; then
    oldest="$(echo "$versions" | head -1)"
    [ "$oldest" != "$newest" ] || fail "the repository holds one rabbit-ears version; nothing to upgrade from"
    step "install rabbit-ears $oldest"
    apt-get install -y -q "rabbit-ears=$oldest" 2>&1 | tee /tmp/install.log
    [ "$(dpkg-query -W -f '${Version}' rabbit-ears)" = "$oldest" ] || fail "rabbit-ears $oldest is not installed"
    echo 'RABBIT_EARS_PORT=8488' >> /etc/rabbit-ears/rabbit-ears.env
    step "upgrade to rabbit-ears $newest"
    apt-get install -y -q rabbit-ears
    grep -qx 'RABBIT_EARS_PORT=8488' /etc/rabbit-ears/rabbit-ears.env || fail "the upgrade replaced the edited env file"
    sed -i '/^RABBIT_EARS_PORT=8488$/d' /etc/rabbit-ears/rabbit-ears.env
else
    step "install rabbit-ears"
    apt-get install -y -q rabbit-ears 2>&1 | tee /tmp/install.log
fi
! grep '^adduser:' /tmp/install.log || fail "adduser complained on the first install"
[ "$(dpkg-query -W -f '${Version}' rabbit-ears)" = "$newest" ] || fail "rabbit-ears $newest is not installed"

step "files"
[ -x /usr/bin/rabbit-ears ] || fail "no /usr/bin/rabbit-ears"
[ -f /usr/lib/systemd/system/rabbit-ears.service ] || fail "no unit"
[ "$(stat -c '%a %U' /etc/rabbit-ears/rabbit-ears.env)" = "640 root" ] || fail "env file mode"
grep -q /etc/rabbit-ears/rabbit-ears.env <<<"$(dpkg-query -W -f '${Conffiles}' rabbit-ears)" || fail "env file is no conffile"
[ -L /etc/systemd/system/multi-user.target.wants/rabbit-ears.service ] || fail "the unit is not enabled"

step "user"
uid="$(id -u rabbit-ears)"
[ "$uid" -lt 1000 ] || fail "rabbit-ears is no system user (uid $uid)"
[ "$(stat -c '%a %U %G' /var/lib/rabbit-ears)" = "750 rabbit-ears rabbit-ears" ] || fail "data dir ownership"

step "ffmpeg"
# The PATH rabbit-ears.service sets.
unit_path="$(sed -n 's/^Environment=PATH=//p' /usr/lib/systemd/system/rabbit-ears.service)"
ffmpeg="$(PATH="$unit_path" command -v ffmpeg)"
major="$("$ffmpeg" -hide_banner -version | sed -n '1s/^ffmpeg version [^0-9]*\([0-9]*\).*/\1/p')"
echo "$ffmpeg is major version $major; rabbit-ears-ffmpeg is $(dpkg-query -W -f '${Status}' rabbit-ears-ffmpeg 2>/dev/null || echo absent)"
[ "${major:-0}" -ge 8 ] || fail "$ffmpeg is older than 8"
# The scale options the server's HDR-to-SDR conversion passes, which ffmpeg 7
# lacks.
"$ffmpeg" -hide_banner -loglevel error -f lavfi -i testsrc=size=64x64:duration=0.1 \
    -vf scale=64:64:out_transfer=bt709:out_primaries=bt709:out_color_matrix=bt709:intent=perceptual \
    -c:v libx264 -f null - || fail "$ffmpeg cannot tone-map as the server asks"
encoders="$("$ffmpeg" -hide_banner -encoders)"
grep -q libx264 <<<"$encoders" || fail "$ffmpeg has no libx264"
grep -q libx265 <<<"$encoders" || fail "$ffmpeg has no libx265"
[ -x "$(PATH="$unit_path" command -v ffprobe)" ] || fail "no ffprobe on the unit's PATH"

step "unit"
apt-get install -y -qq --no-install-recommends systemd >/dev/null
# Only rabbit-ears.service's own lines count; a container lacks units it names.
systemd-analyze verify /usr/lib/systemd/system/rabbit-ears.service 2>&1 | tee /tmp/verify.log || true
! grep 'rabbit-ears.service:' /tmp/verify.log || fail "systemd-analyze verify found problems"
# The check can fail: an unknown key in a copy of the unit is reported.
mkdir -p /tmp/broken
sed 's/^Restart=on-failure$/&\nNoSuchKey=1/' /usr/lib/systemd/system/rabbit-ears.service > /tmp/broken/rabbit-ears.service
grep -q 'rabbit-ears.service:.*NoSuchKey' <<<"$(systemd-analyze verify /tmp/broken/rabbit-ears.service 2>&1)" ||
    fail "systemd-analyze verify does not report an unknown key"

step "serve"
# As the unit runs it, with its Environment= lines, less the sandbox a
# container cannot apply.
mapfile -t unit_env < <(sed -n 's/^Environment=//p' /usr/lib/systemd/system/rabbit-ears.service)
cd /var/lib/rabbit-ears
setpriv --reuid=rabbit-ears --regid=rabbit-ears --init-groups \
    env -i "${unit_env[@]}" /usr/bin/rabbit-ears >/tmp/server.log 2>&1 &
server=$!
for _ in $(seq 60); do
    curl -fsS http://127.0.0.1:8477/api/v2/health >/dev/null 2>&1 && break
    kill -0 "$server" 2>/dev/null || { cat /tmp/server.log; fail "the server exited"; }
    sleep 1
done
curl -fsS http://127.0.0.1:8477/api/v2/health || { cat /tmp/server.log; fail "the server does not answer"; }
echo
kill "$server"
wait "$server" || true
[ -f /var/lib/rabbit-ears/rabbit-ears.db ] || fail "the server made no database"
# The README's recovery command reaches the service's database.
reset="$(setpriv --reuid=rabbit-ears --regid=rabbit-ears --init-groups \
    env RABBIT_EARS_DB=/var/lib/rabbit-ears/rabbit-ears.db rabbit-ears reset-password nobody@example.com 2>&1 || true)"
grep -q 'no account has the email nobody@example.com' <<<"$reset" || fail "reset-password: $reset"
cd /

step "remove"
apt-get remove -y -qq rabbit-ears
[ ! -e /usr/bin/rabbit-ears ] || fail "remove left the binary"
[ -f /etc/rabbit-ears/rabbit-ears.env ] || fail "remove took the env file"
[ -d /var/lib/rabbit-ears ] || fail "remove took the data"

step "purge"
apt-get purge -y -qq rabbit-ears
[ ! -e /etc/rabbit-ears ] || fail "purge left /etc/rabbit-ears"
[ ! -e /var/lib/rabbit-ears ] || fail "purge left /var/lib/rabbit-ears"
[ ! -e /etc/systemd/system/multi-user.target.wants/rabbit-ears.service ] || fail "purge left the unit enabled"

step "reinstall"
apt-get install -y -qq rabbit-ears
[ -L /etc/systemd/system/multi-user.target.wants/rabbit-ears.service ] || fail "a reinstall is not enabled"

printf '\nPASS\n'
