{
  pkgs ? import <nixpkgs> { },
  ...
}:
{
  hyprland-preview-share-picker = pkgs.callPackage ../pkgs/hyprland-preview-share-picker { };
  dev-scripts = pkgs.callPackage ../pkgs/dev-scripts { };
  niri-scratchpad = pkgs.callPackage ../pkgs/niri-scratchpad { };
  buzz-app = pkgs.callPackage ../pkgs/buzz-app { };
}
