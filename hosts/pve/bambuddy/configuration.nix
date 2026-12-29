# bambuddy — Bambu Lab printer management (https://github.com/maziggy/bambuddy).
#
#   Web UI:       https://bambuddy.fable-company.ts.net   (tailnet only)
#   Database:     /srv/bambuddy                 (VM disk: SQLite must not be on NFS)
#   Print files:  /mnt/bambuddy                 (TrueNAS HDDs, NFS 192.168.0.250:/mnt/default/configs/bambuddy)
#
# Install: cd hosts/pve/bambuddy/terraform && terraform init && terraform apply
#          then on the VM: sudo tailscale up
# Deploy:  nixos-rebuild switch --flake .#pve-bambuddy --target-host andre@bambuddy --sudo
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
    ]
    ++ lib.custom.scanPaths ./modules;

  networking.hostName = "bambuddy";
  time.timeZone = "America/Sao_Paulo";

  environment.systemPackages = with pkgs; [
    vim
    git
    htop
    helix
  ];

  services = {
    tailscale.enable = true;
    resolved = {
      enable = true;
      settings.Resolve.DNSSEC = "false";
    };
  };

  zramSwap.enable = true;

  system.stateVersion = "26.11";
}
