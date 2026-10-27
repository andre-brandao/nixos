{
  lib,
  stdenv,
  rustPlatform,
  buzz-source,
  buzz-sidecars,
  fetchurl,
  cargo-tauri,
  nodejs_24,
  pnpm_11,
  fetchPnpmDeps,
  pnpmConfigHook,
  pkg-config,
  cmake,
  perl,
  wrapGAppsHook3,
  alsa-lib,
  bash,
  coreutils,
  findutils,
  git,
  gnugrep,
  gnused,
  glib-networking,
  gst_all_1,
  gtk3,
  libayatana-appindicator,
  libopus,
  libsoup_3,
  openssl,
  webkitgtk_4_1,
  xdotool,
  vulkan-loader,
  withMeshLlm ? true,
}:

# Buzz 0.x desktop app (block/buzz), built from source with the sidecars
# bundled. Ported from fosskar/buzz-flake with NixOS-specific fixes below.

let
  # sherpa-onnx-sys downloads a prebuilt static library archive from GitHub in
  # its build script. SHERPA_ONNX_ARCHIVE_DIR makes it use a local copy instead.
  sherpaVersion = "1.13.4";
  sherpaArchives = {
    x86_64-linux = {
      name = "sherpa-onnx-v${sherpaVersion}-linux-x64-static-lib.tar.bz2";
      hash = "sha256-dobFTDh6slsTqdsB1HHgPKWk+2aFGnv4XZLoRzZyc9I=";
    };
    aarch64-linux = {
      name = "sherpa-onnx-v${sherpaVersion}-linux-aarch64-static-lib.tar.bz2";
      hash = "sha256-9DD+zbDTlSjbHUmy4oPcTgt9R4T0H8aOr8stWxhu6hI=";
    };
  };
  sherpaArchive =
    sherpaArchives.${stdenv.hostPlatform.system}
      or (throw "buzz-desktop: no sherpa-onnx prebuilt archive for ${stdenv.hostPlatform.system}");
  sherpaArchiveDir = fetchurl {
    inherit (sherpaArchive) name hash;
    url = "https://github.com/k2-fsa/sherpa-onnx/releases/download/v${sherpaVersion}/${sherpaArchive.name}";
    downloadToTemp = true;
    recursiveHash = true;
    postFetch = ''
      mkdir -p $out
      mv "$downloadedFile" "$out/${sherpaArchive.name}"
    '';
  };

  # Tools managed agents shell out to via buzz-dev-mcp.
  agentPath = lib.makeBinPath [
    bash
    coreutils
    findutils
    git
    gnugrep
    gnused
  ];
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "buzz-desktop";
  inherit (buzz-source) version src;

  cargoRoot = "desktop/src-tauri";
  buildAndTestSubdir = "desktop/src-tauri";

  buildFeatures = lib.optionals withMeshLlm [ "mesh-llm" ];

  cargoHash = buzz-source.desktopCargoHash;

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    pnpm = pnpm_11;
    fetcherVersion = 4;
    pnpmWorkspaces = [ "buzz" ];
    hash = buzz-source.desktopPnpmHash;
  };

  pnpmWorkspaces = [ "buzz" ];

  nativeBuildInputs = [
    cargo-tauri.hook
    rustPlatform.bindgenHook
    nodejs_24
    pnpm_11
    pnpmConfigHook
    pkg-config
    cmake
    perl
    wrapGAppsHook3
  ];

  buildInputs = [
    alsa-lib
    # GIO TLS backend (libgiognutls). Without it WebKit's fetch() fails every
    # https:// request with "Load failed" — the WebSocket still works because
    # Tauri routes it through Rust, not the webview.
    glib-networking
    # webkitgtk resolves its media pipeline through the plugin registry at
    # runtime; without these the web process finds no appsink/appsrc and the
    # window stays blank. wrapGAppsHook3 turns them into
    # GST_PLUGIN_SYSTEM_PATH_1_0.
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-bad
    gst_all_1.gst-libav
    gtk3
    libayatana-appindicator
    libopus
    libsoup_3
    openssl
    webkitgtk_4_1
    xdotool
  ];

  postPatch = ''
    # Compositing is disabled in preFixup, and webkitgtk aborts in
    # startViewTransition without it.
    substituteInPlace desktop/src/app/communityViewTransition.ts \
      --replace-fail 'if (!document.startViewTransition) {' 'if (true) {'

    # Managed-agent discovery probes a login shell to build the agents' PATH
    # and hardcodes /bin/zsh + /bin/bash, neither of which exists on NixOS.
    # Point the probe at the system zsh (so agents inherit the user's real
    # PATH) with a store bash as fallback.
    substituteInPlace desktop/src-tauri/src/managed_agents/discovery/login_shell.rs \
      --replace-fail 'vec![PathBuf::from("/bin/zsh"), PathBuf::from("/bin/bash")]' \
        'vec![PathBuf::from("/run/current-system/sw/bin/zsh"), PathBuf::from("${lib.getExe bash}")]'
    substituteInPlace desktop/src-tauri/src/commands/agent_discovery.rs \
      --replace-fail 'std::path::Path::new("/bin/zsh")' \
        'std::path::Path::new("/run/current-system/sw/bin/zsh")' \
      --replace-fail 'std::path::PathBuf::from("/bin/zsh")' \
        'std::path::PathBuf::from("/run/current-system/sw/bin/zsh")' \
      --replace-fail 'std::path::PathBuf::from("/bin/bash")' \
        'std::path::PathBuf::from("${lib.getExe bash}")'
  '';

  dontUseCmakeConfigure = true;

  env = {
    SHERPA_ONNX_ARCHIVE_DIR = sherpaArchiveDir;
    # Several dependencies still ship pre-3.5 CMakeLists files.
    CMAKE_POLICY_VERSION_MINIMUM = "3.5";
  };

  # Tauri validates every `externalBin` entry at compile time, so the sidecars
  # must be in place with the host triple suffix before the bundle is built.
  preBuild = ''
    mkdir -p desktop/src-tauri/binaries
    for bin in ${lib.concatStringsSep " " buzz-sidecars.sidecarNames}; do
      install -m755 ${buzz-sidecars}/bin/$bin \
        desktop/src-tauri/binaries/$bin-${stdenv.hostPlatform.rust.rustcTarget}
    done
  '';

  doCheck = false;

  # WEBKIT_*: what `--safe-rendering` sets. The flag itself cannot be used: the
  # bundled sidecars share this wrapper and buzz-acp rejects unknown arguments.
  # Hardware GL compositing fails on NixOS, so force the SHM/no-compositing path.
  #
  # BUZZ_SHELL / PATH: buzz-dev-mcp spawns bare `bash` off the PATH it inherits
  # from this process, so pin a real bash and append the tools agents invoke.
  preFixup = ''
    gappsWrapperArgs+=(
      --set-default WEBKIT_DMABUF_RENDERER_FORCE_SHM 1
      --set-default WEBKIT_DISABLE_COMPOSITING_MODE 1
      --set-default BUZZ_SHELL ${lib.getExe bash}
      --suffix PATH : ${agentPath}
    )
  ''
  + lib.optionalString withMeshLlm ''
    gappsWrapperArgs+=(
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath [
          stdenv.cc.cc.lib
          vulkan-loader
        ]
      }"
    )
  '';

  # The bundled entry ships an empty `Categories=`, which leaves the app
  # unsorted in application menus.
  postInstall = ''
    substituteInPlace $out/share/applications/Buzz.desktop \
      --replace-fail 'Categories=' 'Categories=Network;InstantMessaging;Chat;'
  '';

  passthru.updateScript = ./update.sh;

  meta = buzz-source.meta // {
    description = "Buzz desktop app";
    mainProgram = "buzz-desktop";
  };
})
