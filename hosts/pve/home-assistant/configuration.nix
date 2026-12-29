# home-assistant — home automation (https://www.home-assistant.io).
#
#   Web UI:  https://home-assistant.fable-company.ts.net   (tailnet only)
#   Data:    /srv/home-assistant   (VM disk: config, SQLite history, backups)
#
# Install: cd hosts/pve/home-assistant/terraform && terraform init && terraform apply
#          then on the VM: sudo tailscale up
# First run: Home Assistant rejects Traefik until told to trust it, and that is
#          a UI setting (YAML `http:` is deprecated since 2026.8). So once:
#            ssh -L 8123:127.0.0.1:8123 andre@home-assistant
#          open http://localhost:8123, create the account, then in Settings >
#          System > Network > HTTP server turn on "Trust X-Forwarded-For", add
#          127.0.0.1 to "Trusted proxies", save, and confirm within 5 minutes.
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
