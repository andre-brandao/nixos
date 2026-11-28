# This is your system's configuration file.
# Use this to configure your system environment (it replaces /etc/nixos/configuration.nix)
{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  # userSettings,
  settings,
  ...
}:
{
  # You can import other NixOS modules here
  imports = [
    # Import your generated (nixos-generate-config) hardware configuration
    ./hardware-configuration.nix
  ]
  ++ map lib.custom.relativeToNixOSModules [
    "programs/gaming.nix"
    "programs/docker.nix"
    "programs/virtualization.nix"
    "programs/niri.nix"
    "style.nix"
    "nix.nix"
    "bluetooth.nix"
    "gc.nix"
    "sound.nix"
    "locale.nix"
    "bootloader.nix"
  ]
  ++ lib.custom.scanPaths ./modules;

  environment.systemPackages = with pkgs; [
    # helix
    vim
    wget
    zsh
    git
    wireguard-tools
    proton-vpn

  ];

  fonts.fontDir.enable = true;
  # USERS
  users.users.${settings.username} = {
    isNormalUser = true;
    # description = settings.name;
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
    shell = pkgs.zsh;
  };

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";
    users.${settings.username} = import ./home.nix;
    extraSpecialArgs = {
      # inherit pkgs-unstable;
      inherit inputs outputs;
      inherit settings;
    };
  };

  environment.shells = with pkgs; [ zsh ];
  users.defaultUserShell = pkgs.zsh;
  programs = {
    zsh.enable = true;
    nix-ld.enable = true;
  };
  environment.pathsToLink = [ "/share/zsh" ];
  security.polkit.enable = true;

  # firmware updater
  services.fwupd.enable = true;
  services = {
    tailscale.enable = true;
    resolved = {
      enable = true;
      settings.Resolve.DNSSEC = "false";
    };
  };

  # cross compilation for aarch64
  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];
  # https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion

  system.stateVersion = "23.11";
}
