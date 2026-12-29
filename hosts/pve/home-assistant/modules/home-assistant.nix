# Home Assistant, native NixOS service. Package from unstable: Home Assistant
# releases monthly and stable stays on one release.
#
# Update:           nix flake update nixpkgs-unstable, then deploy
# Add a device:     its integration's name in `extraComponents` (from the URL
#                   https://www.home-assistant.io/integrations/<name>), deploy,
#                   then add it in Settings > Devices & services
# Add an automation: in `"automation nix"` here, or in the UI
{ lib, pkgs, ... }:
let
  # Home Assistant refuses requests from a proxy it doesn't trust. This is a UI
  # setting since 2026.8 (`http:` in YAML is deprecated), stored in this file.
  # Written only if missing. Version 1 of the format on purpose: Home Assistant
  # upgrades it and fills in the rest.
  httpSettings = pkgs.writeText "hass-http.json" (
    builtins.toJSON {
      version = 1;
      minor_version = 1;
      key = "http";
      data = {
        use_x_forwarded_for = true;
        trusted_proxies = [ "127.0.0.1" ]; # traefik
      };
    }
  );
in
{
  services.home-assistant = {
    enable = true;
    package = pkgs.unstable.home-assistant.overrideAttrs { doInstallCheck = false; };

    extraComponents = [
      # set up by the first-run wizard
      "default_config"
      "esphome"
      "google_translate"
      "met"
      "radio_browser"
      "shopping_list"
      # faster compression; Home Assistant warns without it
      "isal"
    ];

    config = {
      default_config = { };

      # Name, location, time zone and units come from the first-run wizard.
      # Setting any of them here locks all of them in the UI.
      homeassistant.time_zone = null;

      "automation nix" = [ ];
      # made in the UI
      "automation ui" = "!include automations.yaml";
      "scene ui" = "!include scenes.yaml";
      "script ui" = "!include scripts.yaml";
    };
  };

  # the includes must exist, or Home Assistant starts in recovery mode
  systemd.tmpfiles.rules = map (f: "f /var/lib/hass/${f}.yaml 0600 hass hass -") [
    "automations"
    "scenes"
    "scripts"
  ];

  systemd.services.home-assistant.preStart = lib.mkAfter ''
    if [ ! -e /var/lib/hass/.storage/http ]; then
      install -d -m 0700 /var/lib/hass/.storage
      install -m 0600 ${httpSettings} /var/lib/hass/.storage/http
    fi
  '';

  # Device discovery. 8123 stays closed: only traefik talks to it.
  networking.firewall.allowedUDPPorts = [
    1900 # SSDP
    5353 # mDNS
  ];
}
