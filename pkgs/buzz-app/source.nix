{ lib, fetchFromGitHub }:

# Pinned block/buzz checkout the sidecars (CLI helpers) are built from.
# `version` is the desktop release it was cut from. Bump with ./update.sh.
rec {
  version = "0.5.28";

  rev = "f87c10895ea35a9a2cea629fef1d7532a3fecbc5";

  src = fetchFromGitHub {
    owner = "block";
    repo = "buzz";
    inherit rev;
    hash = "sha256-NEsLQwcoQ2zTgznFgGFGNgYPnoclicNVycSEjl7I0Wo=";
  };

  # Root workspace Cargo.lock (sidecars), vendored with fetchCargoVendor.
  # importCargoLock cannot handle this lock: it carries sqlx-core 0.9.0 twice
  # (crates.io and the launchbadge/sqlx fork pinned via [patch.crates-io]).
  cargoHash = "sha256-UQ8qNqoeDwkwhmVZebi++gb2GP61dr1Zv2QU9mJ6KJ8=";

  meta = {
    homepage = "https://github.com/block/buzz";
    license = lib.licenses.asl20;
    platforms = lib.platforms.linux;
  };
}
