# Print files on TrueNAS: a dataset (and NFS export) just for bambuddy.
{ ... }:
{
  boot.supportedFilesystems = [ "nfs" ];
  services.rpcbind.enable = true;

  fileSystems."/mnt/bambuddy" = {
    # LAN IP, not `truenas`: that name only resolves via Tailscale MagicDNS,
    # which isn't up yet at boot.
    device = "192.168.0.250:/mnt/default/configs/bambuddy";
    fsType = "nfs";
    options = [
      "_netdev"
      "noauto"
      "x-systemd.automount"
      "x-systemd.mount-timeout=30"
      "x-systemd.idle-timeout=0"
    ];
  };
}
