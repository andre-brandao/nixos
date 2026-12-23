{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  wrapGAppsHook3,
  dbus,
  glib-networking,
  gst_all_1,
  gtk3,
  libayatana-appindicator,
  libsoup_3,
  openssl,
  webkitgtk_4_1,
}:

# Buzz desktop app repackaged from the official stable `.deb` (block/buzz-app
# releases). Minutes instead of a ~40 min Tauri build; ships its own goose-acp,
# buzz-agent-command and `buzz` CLI under lib/Buzz Foundation/bin. Bump by
# changing `version` and `hash` (nix-prefetch-url the new .deb).
stdenv.mkDerivation (finalAttrs: {
  pname = "buzz-app";
  version = "1.0.22";

  src = fetchurl {
    url = "https://github.com/block/buzz-app/releases/download/v${finalAttrs.version}/Buzz_${finalAttrs.version}_amd64.deb";
    hash = "sha256-LUBYFrF1tRBx4uVDfAcMIU0EeYtNOGcN0cOmGv1XUrA=";
  };

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    wrapGAppsHook3
  ];

  buildInputs = [
    dbus
    glib-networking
    # webkitgtk resolves its media pipeline through the plugin registry at
    # runtime; wrapGAppsHook3 turns these into GST_PLUGIN_SYSTEM_PATH_1_0.
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-bad
    gst_all_1.gst-libav
    gtk3
    libayatana-appindicator
    libsoup_3
    openssl
    stdenv.cc.cc.lib
    webkitgtk_4_1
  ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r usr/* $out/
    # The bundled entry ships an empty `Categories=`.
    substituteInPlace "$out/share/applications/Buzz Foundation.desktop" \
      --replace-fail 'Categories=' 'Categories=Network;InstantMessaging;Chat;'
    runHook postInstall
  '';

  # Safe-rendering defaults (hardware GL compositing fails on NixOS); the tray
  # icon library is dlopen'ed, so autoPatchelf cannot see it.
  preFixup = ''
    gappsWrapperArgs+=(
      --set-default WEBKIT_DMABUF_RENDERER_FORCE_SHM 1
      --set-default WEBKIT_DISABLE_COMPOSITING_MODE 1
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ libayatana-appindicator ]}
    )
  '';

  # Put the bundled CLI on PATH; after fixup, so it is not GApps-wrapped.
  postFixup = ''
    ln -s "$out/lib/Buzz Foundation/bin/buzz" $out/bin/buzz
  '';

  meta = {
    description = "Buzz desktop app (official stable .deb)";
    homepage = "https://github.com/block/buzz-app";
    license = lib.licenses.asl20;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "Buzz";
  };
})
