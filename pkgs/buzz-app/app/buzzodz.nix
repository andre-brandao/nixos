{
  rustPlatform,
  buzz-app-source,
  pkg-config,
  dbus,
}:

# `buzzodz`, the Buzz 1.0 plugin manager CLI (crates/plugin-manager): scaffold,
# build, sign, install and reload plugins in the profile the desktop app reads.
# Shares the root Cargo.lock, and so the vendor hash, with buzz-app.
rustPlatform.buildRustPackage {
  pname = "buzzodz";
  inherit (buzz-app-source) version src cargoHash;

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ dbus ];

  cargoBuildFlags = [
    "--package=buzzodz-plugins"
    "--bin=buzzodz"
  ];

  doCheck = false;

  meta = buzz-app-source.meta // {
    description = "Plugin manager CLI for the Buzz 1.0 desktop app";
    mainProgram = "buzzodz";
  };
}
