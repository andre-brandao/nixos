# Media library on TrueNAS (same export the Ubuntu VM mounted).
{ ... }:
{
  boot.supportedFilesystems = [ "nfs" ];
  services.rpcbind.enable = true;

  fileSystems."/mnt/media" = {
    # LAN IP, not `truenas`: that name only resolves via Tailscale MagicDNS,
    # which isn't up yet at boot (mount failed -> every container failed).
    device = "192.168.0.250:/mnt/default/media";
    fsType = "nfs";
    options = [
      "_netdev"
      "noauto"
      "x-systemd.automount"
      "x-systemd.mount-timeout=30"
      "x-systemd.idle-timeout=0"
    ];
  };

  # Container config root (each app's subdir is created in arr.nix).
  systemd.tmpfiles.rules = [ "d /srv/arr 0755 1000 1000 -" ];
}
