# Rabbit Ears apt repository
The signed apt repository that installs the [Rabbit Ears] media server on
Debian 12 and 13 and Ubuntu 22.04 and later, on amd64 and arm64, served by
GitHub Pages at <https://rabbitears-media.github.io/apt/>.

------------------------------------------------------------------------
## Installing
Add the repository and its signing key, then install:
```sh
sudo apt install -y curl ca-certificates
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://rabbitears-media.github.io/apt/rabbit-ears.asc | sudo tee /etc/apt/keyrings/rabbit-ears.asc >/dev/null
curl -fsSL https://rabbitears-media.github.io/apt/rabbit-ears.sources | sudo tee /etc/apt/sources.list.d/rabbit-ears.sources >/dev/null
sudo apt update
sudo apt install rabbit-ears
```

The key's fingerprint is `B4F7 1CC5 66B2 6F68 E1F7 9CD3 F0DD 401D E264 497A`.
The server then runs as the `rabbit-ears` service at `http://<host>:8477`.
- Settings: `/etc/rabbit-ears/rabbit-ears.env`, then
  `sudo systemctl restart rabbit-ears`.
- Data: `/var/lib/rabbit-ears`, owned by the `rabbit-ears` system user, which
  needs read access to the media folders.
- Logs: `journalctl -u rabbit-ears`.
- LAN discovery: the recommended `avahi-daemon` and `avahi-utils`.
- An admin locked out of every device gets a temporary password with
  `sudo -u rabbit-ears env RABBIT_EARS_DB=/var/lib/rabbit-ears/rabbit-ears.db
  rabbit-ears reset-password <email>`.
- `apt purge rabbit-ears` deletes the settings and the data; `apt remove`
  keeps both.

------------------------------------------------------------------------
## Packages
- `rabbit-ears`: the server binary from the server's GitHub release, its
  systemd unit and its settings file. The repository holds the newest three
  releases.
- `rabbit-ears-ffmpeg`: the [jellyfin-ffmpeg] portable build, static, with
  libx264 and libx265, in `/usr/lib/rabbit-ears-ffmpeg/`, which only the
  service puts on its `PATH`. The server needs ffmpeg 8 or later, whose
  `scale` filter does its HDR-to-SDR conversion: `rabbit-ears` depends on the
  distribution's `ffmpeg (>= 8)` where there is one (Ubuntu 26.04 and later),
  and on this package elsewhere (Debian 12 and 13, Ubuntu 22.04 and 24.04).
  It is GPL-3.0-or-later; its copyright file says where its source is.

A package's Debian revision is the count of commits that touched its folder
under `packages/`, so any packaging change ships as a new version. Before it
deploys, `make check-published` refuses a build that would change the bytes
of a file the live repository already serves.

------------------------------------------------------------------------
## Building
Linux with `apt-utils`, `gpg`, `gh`, `curl`, `shellcheck` and Docker; on
macOS, run it in a Debian container.
- `make deps` installs nfpm.
- `make test` builds the newest two server releases, signs them with a
  throwaway key, and installs, upgrades, removes and purges them in a fresh
  container of each supported release.
- `make test-live` installs from the published repository as above.
- `release.yaml` publishes: hourly and on demand, it rebuilds the repository
  when a server release or a commit here is new, signs it with the
  `SIGNING_KEY` Actions secret, tests it, deploys it to Pages and installs
  from the live URL.

------------------------------------------------------------------------
## Repository layout
- `packages/<name>/` each package's nfpm config and the files it installs.
- `scripts/` the build, signing, and test steps the Makefile runs.
- `site/` the static files published beside the repository.


------------------------------------------------------------------------
*End of README*

[jellyfin-ffmpeg]: https://github.com/jellyfin/jellyfin-ffmpeg
[Rabbit Ears]: https://github.com/rabbitears-media/server
