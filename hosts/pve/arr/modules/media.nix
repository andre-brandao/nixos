# Media library on TrueNAS (same mount the Ubuntu VM had in /etc/fstab).
{ ... }:
{
  boot.supportedFilesystems = [ "nfs" ];
  services.rpcbind.enable = true;

  fileSystems."/mnt/media" = {
    device = "truenas:/mnt/default/media";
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
