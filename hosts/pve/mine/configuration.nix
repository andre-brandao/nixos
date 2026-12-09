{
  pkgs,
  inputs,
  lib,
  ...
}:
{
  imports =
    map lib.custom.relativeToNixOSModules [
      "pve-vm.nix"
      "nix.nix"
      "rex-server.nix"
      # "style.nix"
    ]
    ++ lib.custom.scanPaths ./modules;

  environment.systemPackages = with pkgs; [
    vim
    git
    htop
    tmux
    helix
    # docker
    # docker-compose
  ];

  # Compressed RAM swap: a buffer so memory spikes page out cold data
  # instead of stalling everything on reclaim (there is no disk swap).
  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };

  services = {
    tailscale.enable = true;
    resolved = {
      enable = true;
      settings.Resolve.DNSSEC = "false";
    };
  };

  networking.hostName = "mine";

}
