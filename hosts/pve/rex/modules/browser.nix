# Headless browsers for screenshots and Playwright.
#
#   chromium  — system Chromium:  chromium --headless --screenshot=out.png https://example.com
#   Playwright — let each project download the browser matching its own
#                Playwright version (`npx playwright install chromium`).
#                Those binaries are built for generic Linux, so nix-ld supplies
#                the shared libraries they expect. No PLAYWRIGHT_BROWSERS_PATH
#                pinning: any Playwright version works.
{ pkgs, ... }:
{
  environment.systemPackages = [ pkgs.chromium ];

  programs.nix-ld = {
    enable = true;
    # On top of nix-ld's defaults (zlib, openssl, systemd, ...): what
    # Playwright's Chromium / headless shell links against.
    libraries = with pkgs; [
      glib
      nss
      nspr
      dbus
      atk
      at-spi2-atk
      at-spi2-core
      cups
      libdrm
      libgbm
      mesa
      expat
      alsa-lib
      pango
      cairo
      gtk3
      freetype
      fontconfig
      libxkbcommon
      libx11
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxrandr
      libxcb
      libxshmfence
    ];
  };

  # Fonts so screenshots don't render tofu boxes.
  fonts = {
    enableDefaultPackages = true;
    packages = with pkgs; [
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
      liberation_ttf
    ];
  };
}
