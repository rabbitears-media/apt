@./README.md

- Package names, the `rabbit-ears` service and user, `/var/lib/rabbit-ears`
  and `/etc/rabbit-ears/rabbit-ears.env` match the `rabbitears-media/rpm`
  packages; change them in both or neither.
- Everything that shapes a package's contents lives in its
  `packages/<name>/` folder, which its Debian revision counts; logic in
  `scripts/` must not change what a package holds.
- A published package version's bytes never change: builds are reproducible
  (fixed file times, the ffmpeg package's from its last commit, so `main` is
  never rewritten), and `make check-published` holds a rebuild to the live
  bytes. A change that alters a package's bytes outside its folder, such as
  a new nfpm, must also touch that folder to raise the revision.
- Never commit a secret key. `SIGNING_KEY` exists only as an Actions secret;
  tests sign with the throwaway key `make test-key` makes.
- The maintainer scripts follow what `dh_installsystemd` generates: enable on
  install, restart on upgrade, keep an admin's disable, purge removes data but
  keeps the system user.
- To move to a new jellyfin-ffmpeg release, set the version and both
  archives' SHA-256 in `packages/rabbit-ears-ffmpeg/upstream.env`.
