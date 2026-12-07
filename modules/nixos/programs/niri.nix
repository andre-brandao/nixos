{
  config,
  pkgs,
  settings,
  lib,
  ...
}:
{
  imports = [
    ../fonts.nix
    ./ags.nix
  ];

  programs.niri.enable = true;

  services.greetd =
    let
      tuigreet = "${pkgs.tuigreet}/bin/tuigreet";
      # Its "import-environment without a list of variable names is
      # deprecated" warning is harmless: niri imports everything on purpose.
      session = "niri-session";
      # Stylix palette when the host has it, else Stylix's current defaults.
      c =
        if config.lib ? stylix then
          lib.mapAttrs (_: v: "#${v}") config.lib.stylix.colors
        else
          {
            base00 = "#181818";
            base03 = "#585858";
            base05 = "#d8d8d8";
            base0A = "#f7ca88";
            base0B = "#a1b56c";
            base0C = "#86c1b9";
            base0D = "#7cafc2";
            base0E = "#ba8baf";
          };
      args = [
        "--greeting 'Welcome back'"
        "--asterisks"
        "--asterisks-char '•'"
        "--remember"
        # Clock and battery widgets.
        "--time"
        "--time-format '%A, %d %B  ·  %H:%M'"
        "--battery"
        # Look: a narrower box, some air, and the Stylix colours.
        "--width 60"
        "--window-padding 2"
        "--container-padding 2"
        "--theme '${
          lib.concatStringsSep ";" [
            "border=${c.base0D}"
            "text=${c.base05}"
            "prompt=${c.base0B}"
            "time=${c.base0E}"
            "action=${c.base03}"
            "button=${c.base0A}"
            "container=${c.base00}"
            "input=${c.base05}"
          ]
        }'"
        # Animated background (F5 switches it, or to none).
        "--background matrix"
        "--background-fps 20"
        "--matrix-colors '${c.base0B},${c.base0C},${c.base03}'"
        # F12 menu: shutdown / reboot.
        "--power-shutdown 'systemctl poweroff'"
        "--power-reboot 'systemctl reboot'"
        # --cmd makes niri the default session (F3 still lists the others).
        # No --remember-user-session: it remembers the session's .desktop by
        # a store path that every rebuild changes, so nothing was preselected.
        "--cmd ${session}"
      ];
    in

    {
      enable = true;
      settings = {
        # initial_session = {
        #   command = "${session}";
        #   user = settings.username;
        # };
        default_session = {
          command = "${tuigreet} ${lib.concatStringsSep " " args}";
          user = settings.username;
        };
      };
    };

  services.xserver.videoDrivers = [ "modesetting" ];

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      # intel-media-sdk
      # Required for modern Intel GPUs (Xe iGPU and ARC)
      intel-media-driver # VA-API (iHD) userspace
      vpl-gpu-rt # oneVPL (QSV) runtime

      # Optional (compute / tooling):
      intel-compute-runtime # OpenCL (NEO) + Level Zero for Arc/Xe
      # NOTE: 'intel-ocl' also exists as a legacy package; not recommended for Arc/Xe.
      # libvdpau-va-gl       # Only if you must run VDPAU-only apps
    ];
  };

  # May help if FFmpeg/VAAPI/QSV init fails (esp. on Arc with i915):
  hardware.enableRedistributableFirmware = true;
  boot.kernelParams = [
    "i915.enable_guc=3"
    # "i915.force_probe=8a52"
    "i915.enable_psr=0" # Disable Panel Self Refresh — causes black screen on external monitors
    "i915.enable_dc=0" # Disable display C-states (DC5/DC6/DC9) — causes external monitor to go black on Tiger Lake
  ];

  # May help services that have trouble accessing /dev/dri (e.g., jellyfin/plex):
  # users.users.<service>.extraGroups = [ "video" "render" ];
  users.users.${settings.username}.extraGroups = [
    "video"
    "render"
  ];

  environment = {
    systemPackages = with pkgs; [
      xwayland-satellite

      morewaita-icon-theme
      adwaita-icon-theme

      wl-clipboard
      wl-gammactl
      pavucontrol
      playerctl
      brightnessctl
      libnotify

      awww
      nautilus
      # alacritty
      # kdePackages.qtwayland
      # kdePackages.qtsvg
    ];

    sessionVariables = {
      NIXOS_OZONE_WL = "1";
      WLR_NO_HARDWARE_CURSORS = "1";
      LIBVA_DRIVER_NAME = "iHD"; # Prefer the modern iHD backend
      # VDPAU_DRIVER = "va_gl";      # Only if using libvdpau-va-gl
      # WLR_DRM_NO_ATOMIC = "1"; # Disable atomic KMS — was causing no framebuffer output on external monitor
    };
  };
}
