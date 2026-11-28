{
  rustPlatform,
  buzz-source,
  cmake,
  pkg-config,
  perl,
  openssl,
  protobuf,
}:

# The CLI helpers still used outside the (removed) 0.x desktop app: the `buzz`
# CLI and git-credential-nostr for relay git. The other sidecars (buzz-acp,
# buzz-agent, buzz-backend-kubernetes, buzz-dev-mcp) only served that app.
rustPlatform.buildRustPackage (_finalAttrs: {
  pname = "buzz-sidecars";
  inherit (buzz-source) version src;

  inherit (buzz-source) cargoHash;

  nativeBuildInputs = [
    cmake
    pkg-config
    perl
    protobuf
  ];

  buildInputs = [ openssl ];

  dontUseCmakeConfigure = true;

  cargoBuildFlags = [
    "--package=git-credential-nostr"
    "--package=buzz-cli"
  ];

  doCheck = false;

  meta = buzz-source.meta // {
    description = "Buzz CLI and git-credential-nostr";
    mainProgram = "buzz";
  };
})
