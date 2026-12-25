@./README.md

- Package names, the `rabbit-ears` service and user, `/var/lib/rabbit-ears`
  and `/etc/rabbit-ears/rabbit-ears.env` match the `rabbitears-media/rpm`
  packages; change them in both or neither.
- Everything that shapes a package's contents lives in its
  `packages/<name>/` folder, which its Debian revision counts; logic in
  `scripts/` must not change what a package holds.
- A published package version's bytes never change: builds are reproducible
  (fixed file times), and a rebuild of the same version must match.
- Never commit a secret key. `SIGNING_KEY` exists only as an Actions secret;
  tests sign with the throwaway key `make test-key` makes.
- The maintainer scripts follow what `dh_installsystemd` generates: enable on
  install, restart on upgrade, keep an admin's disable, purge removes data but
  keeps the system user.
- To move to a new jellyfin-ffmpeg release, set the version and both
  archives' SHA-256 in `packages/rabbit-ears-ffmpeg/upstream.env`.
