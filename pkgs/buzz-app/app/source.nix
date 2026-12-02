{ lib, fetchFromGitHub }:

# Pinned block/buzz-app checkout. goose-acp (the bundled goose agent) is left
# out on purpose. Upstream only publishes `vX.Y.Z-preview.N.M` prereleases cut from
# main, so `version` is the pinned release's tag without the `v`.
rec {
  version = "1.0.12-preview.2";

  rev = "96bf6dc400e5bfa91dba0d57d7ea01e2484add7b";

  src = fetchFromGitHub {
    owner = "block";
    repo = "buzz-app";
    inherit rev;
    hash = "sha256-AcdBTfnFTbNZ77IvAPd3naIYKKrQmfgyg+Vh1nyvKvQ=";
  };

  cargoHash = "sha256-OSCcIveHTvb+dsvYwZ58U97ZRBA530IPz44I85jp24E=";
  pnpmHash = "sha256-7ss2uBDUhgYtNxKpjfnDQdtlJOPDLTmmbJOLd/3uV3I=";

  meta = {
    homepage = "https://github.com/block/buzz-app";
    license = lib.licenses.asl20;
    platforms = lib.platforms.linux;
  };
}
