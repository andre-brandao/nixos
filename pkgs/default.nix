{
  pkgs ? import <nixpkgs> { },
  ...
}:
let
  buzzPackages = pkgs.callPackage ../pkgs/buzz-app { };
in
{
  hyprland-preview-share-picker = pkgs.callPackage ../pkgs/hyprland-preview-share-picker { };
  dev-scripts = pkgs.callPackage ../pkgs/dev-scripts { };
  niri-scratchpad = pkgs.callPackage ../pkgs/niri-scratchpad { };
  buzz = buzzPackages.buzz-desktop;
  inherit (buzzPackages) buzz-sidecars buzz-app;
}
