# Home Assistant container. Its settings live in the UI (/srv/home-assistant), not here.
#
# Update: bump `image`, rebuild. Read the breaking changes first:
# https://www.home-assistant.io/blog/categories/release-notes/
{ config, ... }:
let
  image = "ghcr.io/home-assistant/home-assistant:2026.12.4";
  root = "/srv/home-assistant";
in
{
  systemd.tmpfiles.rules = [ "d ${root} 0700 root root -" ];

  virtualisation.oci-containers.backend = "podman";
  virtualisation.oci-containers.containers.home-assistant = {
    inherit image;
    environment.TZ = config.time.timeZone;
    volumes = [ "${root}:/config" ];
    extraOptions = [
      "--network=host" # device discovery is LAN multicast/broadcast
      "--cap-add=NET_RAW" # ping and DHCP discovery
      "--stop-timeout=100" # time to write history to SQLite
    ];
  };

  # Device discovery. 8123 stays closed: only traefik talks to it.
  networking.firewall.allowedUDPPorts = [
    1900 # SSDP
    5353 # mDNS
  ];
}
