# arr — media stack (Jellyfin + *arr + qBittorrent behind ProtonVPN).
#
# Migrated from the Ubuntu/compose VM (SERVER/proxmox/terraform/dev/arrflix).
# Apps run as pinned podman containers (modules/arr.nix) on a shared `arrflix`
# network, so the hostnames saved inside each app (sonarr, gluetun, ...) keep
# working. Traefik, homepage and the NFS media mount are native NixOS.
#
#   App config: /srv/arr/<app>     (was /home/docker/arrflix/docker/<app>)
#   Media:      /mnt/media             (NFS 192.168.0.250:/mnt/default/media)
#   Tailnet:    https://arr.fable-company.ts.net/{sonarr,radarr,...}
#
# Deploy: nixos-rebuild switch --flake .#pve-arr --target-host andre@arr --sudo
{
  pkgs,
  lib,
  ...
}:
{
  imports =
    map lib.custom.relativeToNixOSModules [
      "pve-vm.nix"
      "nix.nix"
      "rex-server.nix"
    ]
    ++ lib.custom.scanPaths ./modules;

  # Rex: rex --server arr.fable-company.ts.net
  custom.rexServer = {
    enable = true;
    sessions.arr = [
      {
        name = "downloads";
        command = "journalctl -f -n 50 -u podman-gluetun -u podman-qbittorrent -u podman-decluttarr";
      }
      {
        name = "apps";
        command = "journalctl -f -n 50 -u 'podman-*' -u traefik";
      }
      {
        name = "htop";
        command = "htop";
      }
      {
        name = "shell";
        cwd = "/srv/arr";
      }
    ];
  };

  networking.hostName = "arr";
  time.timeZone = "America/Sao_Paulo";

  environment.systemPackages = with pkgs; [
    vim
    git
    htop
    helix
    rsync
  ];

  services = {
    tailscale.enable = true;
    resolved = {
      enable = true;
      settings.Resolve.DNSSEC = "false";
    };
  };

  zramSwap.enable = true;

  system.stateVersion = "26.05";
}
