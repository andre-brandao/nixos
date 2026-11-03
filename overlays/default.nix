{ inputs, settings, ... }:
let
  additions = final: prev: {
    hyprland-preview-share-picker = final.callPackage ../pkgs/hyprland-preview-share-picker { };
    niri-scratchpad = final.callPackage ../pkgs/niri-scratchpad { };
    # block/buzz CLI helpers, plus the Buzz 1.0 beta app and its plugin CLI,
    # built from source.
    buzzPackages = final.callPackage ../pkgs/buzz-app { };
    buzz-sidecars = final.buzzPackages.buzz-sidecars;
    buzz-app = final.buzzPackages.buzz-app;
    buzzodz = final.buzzPackages.buzzodz;

    steam = prev.steam.override {
      extraArgs = "-cef-disable-gpu-compositing";
    };

  };

  overlay-unstable =
    final: prev:
    let
      system = prev.stdenv.hostPlatform.system;
    in
    rec {
      # unstable = inputs.nixpkgs-unstable.legacyPackages.${prev.stdenv.hostPlatform.system};
      # use this variant if unfree packages are needed:
      unstable = import inputs.nixpkgs-unstable {
        inherit system;
        config.allowUnfree = false;
        config.allowUnfreePredicate =
          pkg: builtins.elem (inputs.nixpkgs.lib.getName pkg) settings.allowUnfree;
        config.permittedInsecurePackages = [
          "electron-39.8.10"
        ];
      };

      stable = import inputs.nixpkgs {
        inherit system;
        config.allowUnfree = false;
        config.allowUnfreePredicate =
          pkg: builtins.elem (inputs.nixpkgs.lib.getName pkg) settings.allowUnfree;
      };

      # from unstable
      hyprland = unstable.hyprland;
      xdg-desktop-portal-hyprland = unstable.xdg-desktop-portal-hyprland;
      # from inputs
      # devenv = inputs.devenv.packages.${system}.default;
      devenv = unstable.devenv;
      # dagger = inputs.dagger.packages.${system}.dagger;
      # walker = inputs.walker.packages.${system}.walker;
      gpuishell = inputs.shell.packages.${system}.default;
      # calelestia = inputs.caelestia.packages.${system}.default;
      # elephant =
      # zen-browser = inputs.zen-browser.packages.${system}.twilight;
    };

in
{

  default = final: prev: (additions final prev) // (overlay-unstable final prev);

}
