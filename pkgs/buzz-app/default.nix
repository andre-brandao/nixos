{ lib, newScope }:

# Nix packaging for block/buzz desktop pieces, ported from
# https://github.com/fosskar/buzz-flake (packages/{buzz-desktop,buzz-sidecars,buzz-app}).
# A scope so the packages resolve each other (buzz-source, buzz-sidecars, ...)
# without polluting the top-level package set.
lib.makeScope newScope (self: {
  # Pinned block/buzz checkout; `version` is the desktop release.
  buzz-source = self.callPackage ./source.nix { };
  buzz-sidecars = self.callPackage ./sidecars.nix { };
  buzz-desktop = self.callPackage ./buzz.nix { };

  # Buzz 1.0 (beta) lives in block/buzz-app with its own pin.
  buzz-app-source = self.callPackage ./app/source.nix { };
  buzz-app-goose-acp = self.callPackage ./app/goose-acp.nix { };
  buzz-app = self.callPackage ./app/package.nix { };
})
