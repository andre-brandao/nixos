{ lib, newScope }:

# Nix packaging for block/buzz pieces, ported from
# https://github.com/fosskar/buzz-flake (packages/{buzz-sidecars,buzz-app}).
# A scope so the packages resolve each other (buzz-source, buzz-sidecars, ...)
# without polluting the top-level package set.
lib.makeScope newScope (self: {
  # Pinned block/buzz checkout, now only for the CLI helpers (`buzz`,
  # git-credential-nostr, ...); the 0.x desktop app is no longer built.
  buzz-source = self.callPackage ./source.nix { };
  buzz-sidecars = self.callPackage ./sidecars.nix { };

  # Buzz 1.0 (beta) lives in block/buzz-app with its own pin.
  buzz-app-source = self.callPackage ./app/source.nix { };
  buzz-app-agent-command = self.callPackage ./app/agent-command.nix { };
  # Official stable .deb; ./app/package.nix is the (slow) from-source build.
  buzz-app = self.callPackage ./app/deb.nix { };
  buzz-app-from-source = self.callPackage ./app/package.nix { };
  buzzodz = self.callPackage ./app/buzzodz.nix { };
})
