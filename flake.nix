{
  description = "deds flake";

  nixConfig = {
    extra-substituters = [
      "https://nix-community.cachix.org/"
      # "https://nix-gaming.cachix.org"
      # "https://hyprland.cachix.org"
      # "https://devenv.cachix.org"
      # "https://walker.cachix.org"
      # "https://walker-git.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      # # "nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4="
      # "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
      # "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
      # "walker.cachix.org-1:fG8q+uAaMqhsMxWjwvk0IMb4mFPFLqHjuvfwQxE4oJM="
      # "walker-git.cachix.org-1:vmC0ocfPWh0S/vRAQGtChuiZBTAe4wiKDeyyXM0/7pM="
    ];
  };

  outputs =
    {
      self,
      nixpkgs,
      systems,
      ...
    }@inputs:
    let
      inherit (self) outputs;

      settings = import ./settings.nix;

      lib = nixpkgs.lib.extend (self: super: { custom = (import ./lib { inherit (nixpkgs) lib; }); });

      forEachSystem = f: lib.genAttrs (import systems) (system: f pkgsFor.${system});
      pkgsFor = lib.genAttrs (import systems) (
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        }
      );
    in
    {
      formatter = forEachSystem (pkgs: pkgs.nixfmt);
      devShells = forEachSystem (pkgs: import ./shell.nix { inherit pkgs; });
      overlays = import ./overlays { inherit inputs outputs settings; };
      templates = import ./templates;
      lib = import ./lib { inherit (nixpkgs) lib; };
      packages = forEachSystem (pkgs: import ./pkgs { inherit pkgs; });

      # packages

      nixosConfigurations = {
        xps = lib.nixosSystem {
          modules = [
            ./hosts/xps/configuration.nix
            inputs.stylix.nixosModules.stylix
            inputs.home-manager.nixosModules.home-manager
            inputs.nixos-hardware.nixosModules.dell-xps-13-9300
          ];
          specialArgs = {
            inherit settings;
            inherit inputs outputs lib;
          };
        };
        wsl = lib.nixosSystem {
          modules = [
            ./hosts/wsl/configuration.nix
            inputs.stylix.nixosModules.stylix
            inputs.home-manager.nixosModules.home-manager
          ];
          specialArgs = {
            # inherit pkgs-unstable;
            inherit settings;
            inherit inputs outputs lib;
          };
        };
        # nix build .#nixosConfigurations.iso.config.system.build.isoImage
        iso = lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
            "${nixpkgs}/nixos/modules/installer/cd-dvd/channel.nix"
            ./hosts/iso/configuration.nix
            # { nixpkgs.hostPlatform = "x86_64-linux"; }
          ];
          specialArgs = {
            inherit settings;
            inherit inputs outputs;
          };
        };

      }
      // lib.custom.scanPveHosts {
        specialArgs = {
          inherit settings lib;
          inherit inputs outputs;
        };
        extraModules = [
          inputs.home-manager.nixosModules.home-manager
          inputs.sops-nix.nixosModules.sops
          inputs.stylix.nixosModules.stylix
          inputs.disko.nixosModules.disko
        ];
      };
    };

  inputs = {
    systems.url = "github:nix-systems/default-linux";
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      inputs.nixpkgs.follows = "nixpkgs"; # only used for its tests
    };
    # The next two are for pinning to stable vs unstable regardless of what the above is set to
    # This is particularly useful when an upcoming stable release is in beta because you can effectively
    # keep 'nixpkgs-stable' set to stable for critical packages while setting 'nixpkgs' to the beta branch to
    # get a jump start on deprecation changes.
    # See also overlays at 'overlays/default.nix"
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      # url = "github:nix-community/home-manager";
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # ===== UTILS ======
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # ====== STYLES ========
    color-schemes = {
      url = "github:andre-brandao/color-schemes";
      flake = false;
    };
    wallpapers = {
      url = "github:andre-brandao/wallpapers";
      flake = false;
    };
    stylix = {
      url = "github:nix-community/stylix/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Rex terminal multiplexer (prebuilt binary). Bumping it restarts the
    # shared server on pve-rex and kills sessions — update deliberately:
    #   nix flake update rex
    rex.url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
    # Little Arms: native Qt/Ghostty client for Rex. Own nixpkgs (unstable):
    # its libghostty-vt build needs zig_0_17.
    little-arms.url = "github:andre-brandao/little-arms/nix-flake";

    # Hex: local voice dictation, built from source. Pinned to a release tag
    # (the default branch is the dev channel). Follows unstable because it needs
    # rustc 1.97+. Its glibc must not be older than the system one, or the Vulkan
    # driver fails to load and the window does not open.
    hex = {
      url = "github:anomalyco/hex/v3.9.1";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.home-manager.follows = "home-manager";
    };


    shell = {
      url = "github:andre-brandao/gpui-shell/dev";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.matugen.inputs.nixpkgs.follows = "nixpkgs";
    };

    # devenv.url = "github:cachix/devenv";
    # Minecraft servers (mine VM). New MC versions/fabric loaders land here:
    #   nix flake update nix-minecraft
    nix-minecraft = {
      url = "github:Infinidoge/nix-minecraft";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # nixos-wsl.url = "github:nix-community/NixOS-WSL/release-26.05";
    # dagger = {
    #   url = "github:dagger/nix";
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };
    # colmena.url = "github:zhaofengli/colmena";
    # spicetify = {
    #   url = "github:Gerg-L/spicetify-nix";
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };
    # zen-browser.url = "github:0xc000022070/zen-browser-flake";
    # elephant.url = "github:abenz1267/elephant";
    # walker = {
    #   url = "github:abenz1267/walker";
    #   inputs.elephant.follows = "elephant";
    # };

  };
}
