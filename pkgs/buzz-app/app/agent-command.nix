{
  rustPlatform,
  buzz-app-source,
}:

# buzz-agent-command (crates/agent-command), the helper upstream's
# scripts/build-agent-command.mjs stages into src-tauri/resources/bin.
# Shares the root Cargo.lock, and so the vendor hash, with buzz-app.
rustPlatform.buildRustPackage {
  pname = "buzz-agent-command";
  inherit (buzz-app-source) version src cargoHash;

  cargoBuildFlags = [ "--package=buzz-agent-command" ];

  doCheck = false;

  meta = buzz-app-source.meta // {
    description = "Agent command helper bundled with the Buzz 1.0 desktop app";
    mainProgram = "buzz-agent-command";
  };
}
