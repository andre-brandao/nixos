# monitoring — Prometheus + Grafana for the homelab and dev/test machines.
#
#   Grafana     http://monitoring:3000      (tailnet only)
#   Prometheus  http://monitoring:9090
#   Targets     modules/prometheus.nix, or JSON files for quick dev/test targets
#
# Install: cd hosts/pve/monitoring/terraform && tofu init && tofu apply
#          then on the VM: sudo tailscale up
# Deploy:  nixos-rebuild switch --flake .#pve-monitoring --target-host andre@monitoring --sudo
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

  networking.hostName = "monitoring";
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

  system.stateVersion = "26.05";
}
