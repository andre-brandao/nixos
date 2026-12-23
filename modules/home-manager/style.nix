{
  inputs,
  config,
  lib,
  pkgs,
  ...
}:
{
  # imports = [
  #   # inputs.stylix.homeManagerModules.stylix
  #   ./gtk.nix
  #   ./qt.nix
  # ];

  # home.file.".currenttheme".text = userSettings.theme;
  # stylix.autoEnable = false;
  stylix = {
    targets = {
      gtk.enable = true;
      gnome.enable = false;
      hyprland.enable = false;
      rofi.enable = true;
      dunst.enable = true;

      kitty.enable = true;
      alacritty.enable = false;
      ghostty.enable = true;
      tmux.enable = true;
      bat.enable = true;
      btop.enable = true;
      fzf.enable = true;
      lazygit.enable = true;

      vim.enable = true;
      #  neovim.enable = true;

      vscode.enable = true;
      mangohud.enable = true;
      # vesktop.enable = true;
      swaync.enable = false;
      spicetify.enable = false;

    };

    opacity = {
      popups = 0.75;
      terminal = 0.75;
    };
    cursor = {
      package = pkgs.bibata-cursors;
      name = "Bibata-Modern-Classic";
      size = 22;
    };
  };

  # Tell apps the desktop is dark (portal color-scheme + GTK prefer-dark).
  # Stylix only sets this through its gnome target, which is disabled above.
  gtk.colorScheme = "dark";

  # GTK
  # TODO: fix this
  # gtk = {
  #   enable = true;
  #   theme = lib.mkDefault {
  #     package = pkgs.flat-remix-gtk;
  #     name = "Flat-Remix-GTK-Grey-Darkest";
  #   };

  #   iconTheme = {
  #     package = pkgs.gnome.adwaita-icon-theme;
  #     name = "Adwaita";
  #   };
  # };

  qt = {
    enable = true;
    # Built into Qt itself, so it works for apps on any Qt 6 version (stable or
    # unstable) and takes the dark Stylix palette and font from GTK.
    platformTheme.name = lib.mkForce "gtk3";
    # Only for Qt 5, whose gtk3 theme has no palette. The package has no Qt 6
    # plugin, so Qt 6 apps ignore it and use Fusion with the palette above.
    style.name = lib.mkForce "adwaita-dark";
    style.package = lib.mkForce pkgs.adwaita-qt;
  };
}
