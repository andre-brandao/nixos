# home-assistant — home automation (https://www.home-assistant.io).
#
#   Web UI:  https://home-assistant.fable-company.ts.net   (tailnet only)
#   Data:    /var/lib/hass   (VM disk: accounts, devices, SQLite history, backups)
#
# Install: cd hosts/pve/home-assistant/terraform && terraform init && terraform apply
#          then on the VM: sudo tailscale up
# Deploy:  nixos-rebuild switch --flake .#pve-home-assistant --target-host andre@home-assistant --sudo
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

  networking.hostName = "home-assistant";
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
