# Bambuddy container. Runs as uid 1000 (the image's entrypoint drops to it).
#
# Update: bump `image`, rebuild. Check https://github.com/maziggy/bambuddy/releases
{
  config,
  lib,
  pkgs,
  ...
}:
let
  image = "ghcr.io/maziggy/bambuddy:1.4.1";
  root = "/srv/bambuddy"; # VM disk: SQLite db, keys, caches, logs
  files = "/mnt/bambuddy"; # HDDs (storage.nix): big files

  # subfolders of /app/data kept on the HDDs
  #   archive  printed 3MFs, thumbnails, photos, timelapses, file library
  #   backups  scheduled backups (Settings > Backup), so they outlive the VM
  onHdd = [
    "archive"
    "backups"
  ];
in
{
  systemd.tmpfiles.rules = [
    "d ${root} 0755 1000 1000 -"
    "d ${root}/data 0755 1000 1000 -"
    "d ${root}/logs 0755 1000 1000 -"
  ];

  virtualisation.oci-containers.backend = "podman";
  virtualisation.oci-containers.containers.bambuddy = {
    inherit image;
    environment = {
      TZ = config.time.timeZone;
      PUID = "1000";
      PGID = "1000";
      # only traefik talks to it
      HOST = "127.0.0.1";
      PORT = "8000";
      TRUSTED_PROXY_IPS = "127.0.0.1"; # real client IPs for the login rate limit
    };
    volumes = [
      "${root}/data:/app/data"
      "${root}/logs:/app/logs"
    ]
    ++ map (d: "${files}/${d}:/app/data/${d}") onHdd;
    extraOptions = [
      "--network=host" # printer discovery is LAN multicast/broadcast
      "--stop-timeout=30" # time to checkpoint SQLite (same as upstream's compose)
    ];
  };

  # Never start without the NFS mount, or files would land on the VM disk.
  systemd.services.podman-bambuddy = {
    unitConfig.RequiresMountsFor = [ files ];
    # as uid 1000, like the container: root may be squashed on the NFS export
    preStart = lib.mkBefore ''
      ${pkgs.util-linux}/bin/setpriv --reuid=1000 --regid=1000 --clear-groups \
        ${pkgs.coreutils}/bin/mkdir -p ${lib.concatMapStringsSep " " (d: "${files}/${d}") onHdd}
    '';
  };

  # Bambu printers announce themselves on this port (discovery in "Add printer").
  networking.firewall.allowedUDPPorts = [ 2021 ];
}
