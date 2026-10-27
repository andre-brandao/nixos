{ lib, fetchFromGitHub }:

# Single pinned upstream checkout shared by buzz-desktop and buzz-sidecars.
# `version` is the desktop release version. Bump with ./update.sh.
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

  # desktop/src-tauri/Cargo.lock, also vendored with fetchCargoVendor.
  desktopCargoHash = "sha256-lB+7VKXczOyJlr+6LP5UtyMKzyJCEXyBeFOi8Rznirw=";

  # pnpm store hash for the desktop workspace.
  desktopPnpmHash = "sha256-KEe9dxmIlwPeLpnTkrwJOd64gAGC/PxOBqMOVGbKyJs=";

  meta = {
    homepage = "https://github.com/block/buzz";
    license = lib.licenses.asl20;
    platforms = lib.platforms.linux;
  };
}
