{
  pkgs,
  lib,
  # pkgs-unstable,
  # userSettings,
  settings,
  inputs,
  ...
}:
{

  imports = [
    # Rex terminal multiplexer: `rex` CLI + personal server (below).
    inputs.rex.homeManagerModules.default
    # Hex voice dictation: `programs.hex` (below).
    inputs.hex.homeManagerModules.default
  ]
  ++ (map lib.custom.relativeToHomeModules [
    "style.nix"

    "programs/niri"

    "programs/qemu.nix"
    "programs/editors/helix"
    "programs/editors/helix/lsp.nix"

    "terminal/shell"
    "terminal/programs/lf"
    "terminal/programs/nix.nix"
    "terminal/programs/git.nix"
    "terminal/programs/zoxide.nix"
    "terminal/programs/cli-collection.nix"
  ]);

  # Personal Rex server as a systemd user service (`journalctl --user -u rex`).
  # home-manager switch never restarts it: after a rex bump,
  # `systemctl --user restart rex` when ready (ends sessions).
  services.rex.enable = true;
  # Start with the niri session, not at login: rex's shells (Little Arms)
  # inherit the server's environment, and at login it has no
  # WAYLAND_DISPLAY/DISPLAY yet, so GUI apps launched from them never show.
  systemd.user.services.rex = {
    Unit.After = [ "graphical-session.target" ];
    Install.WantedBy = lib.mkForce [ "graphical-session.target" ];
  };

  # Local voice dictation (`journalctl --user -u hex`).
  programs.hex = {
    enable = true;
    autostart = true;
    # Portuguese and English: Parakeet v3 detects which one is spoken. An
    # English system would otherwise default to an English-only model.
    model = "parakeet_v3";
    language = "auto";
    installModel = true; # user service downloads it to ~/.local/share/hex
  };

  programs = {
    chromium.enable = true;
    # Managed ~/.ssh/config, so Rex can add its ssh guard (no TERM=xterm-rex
    # sent to hosts without that terminfo).
    ssh = {
      enable = true;
      enableDefaultConfig = false;
    };
    home-manager = {
      enable = true;
      # backupFileExtension = "backup";
    };
  };

  home.username = settings.username;
  home.homeDirectory = "/home/" + settings.username;
  home.packages = with pkgs; [
    firefox
    brave
    unstable.spotify
    unstable.discord
    unstable.teams-for-linux

    # ---- OFFICE ---- #
    # unstable.thunderbird # email client
    unstable.nemo
    unstable.superfile

    # libreoffice-fresh
    # ---- UTILS ---- #
    # unstable.secretspec
    unstable.bitwarden-desktop # Password manager
    bitwarden-cli
    vault

    protonmail-bridge
    # ---- WINDOWS ---- #
    # wine
    # bottles
    # ---- 3D Modeling ---- #
    # blender
    # ---- MEDIA ---- #
    ffmpeg
    obs-studio
    vlc
    # blueman
    # kdenlive
    # ---- DEV UTILS ---- #
    unstable.ghostty
    inputs.little-arms.packages.${pkgs.stdenv.hostPlatform.system}.default # Rex client (Alt+X)
    unstable.zed-editor
    # unstable.jetbrains.idea
    unstable.affine
    godot
    # icon-library
    # postman
    # (wineWowPackages.full.override {
    #   wineRelease = "staging";
    #   mingwSupport = true;
    # })
    # winetricks
    nixd
    devenv
    # unstable.insomnia
    unstable.bruno
    buzz-sidecars # `buzz` CLI, git-credential-nostr
    buzz-app # Buzz 1.0 beta (`Buzz`)
    buzzodz # Buzz 1.0 plugin CLI
    git
    zsh
    gum
    rclone
    # unstable.cachix
    unstable.obsidian

    unstable.freerdp
    remmina

    unstable.herdr
    unstable.ladybird
  ];

  home.sessionVariables =
    let
      editor = "zeditor";
      terminal = "ghostty";
    in
    {
      # BROWSER = userSettings.browser;
      TERM = terminal;
      EDITOR = editor;
      SPAWNEDITOR = (
        if (editor == "hx" || editor == "nvim") then "exec ${terminal} -e ${editor}" else editor
      );
    };

  home.stateVersion = "22.11"; # Please read the comment before changing.
}
