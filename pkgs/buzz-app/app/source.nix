{ lib, fetchFromGitHub }:

# Pinned block/buzz-app checkout. goose-acp (the bundled goose agent) is left
# out on purpose. Upstream only publishes `vX.Y.Z-preview.N.M` prereleases cut from
# main, so `version` is the pinned release's tag without the `v`.
rec {
  version = "0.7.0-preview.210.1";

  rev = "ec443a255b28efe0f13d91924a4082f929d3152a";

  src = fetchFromGitHub {
    owner = "block";
    repo = "buzz-app";
    inherit rev;
    hash = "sha256-k2d2mC0oySBGkK51Ug0l8QPMS1ktOEmV5ONryFLyi+Q=";
  };

  cargoHash = "sha256-SxXxl08SGs4HqfGGm6mN5tBVfwhQxzUYGBa+h4YtHcQ=";
  pnpmHash = "sha256-J+1ZWbbgM0QZnHcoqFBfcXqJcqAxR760qhYKkJMTC/k=";

  meta = {
    homepage = "https://github.com/block/buzz-app";
    license = lib.licenses.asl20;
    platforms = lib.platforms.linux;
  };
}
