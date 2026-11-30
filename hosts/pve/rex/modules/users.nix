# Declarative users for rex. Accounts are fully managed here (mutableUsers =
# false): no passwords, SSH keys only.
#
#   admin     = true -> wheel, passwordless sudo, nix trusted-users
#   tailscale = [...] -> Tailscale logins allowed to act as this account on the
#                        Rex login server (each person lands in their own account)
#   shared    = true -> a pairing account several people may enter explicitly;
#                        it is never anyone's default account
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.users;
  admins = lib.attrNames (lib.filterAttrs (_: u: u.admin) cfg);
  withTailscale = lib.filterAttrs (_: u: u.tailscale != [ ]) cfg;
in
{
  options.custom.users = lib.mkOption {
    default = { };
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          sshKeys = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Authorized SSH public keys (none = no SSH login).";
          };
          admin = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Grant wheel, passwordless sudo and nix trusted-users.";
          };
          tailscale = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            example = [ "alice@github" ];
            description = "Tailscale login names allowed to use this account via the Rex login server.";
          };
          shared = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Shared pairing account: allowed logins may pick it, but it is nobody's default.";
          };
          shell = lib.mkOption {
            type = lib.types.enum [
              "bash"
              "zsh"
            ];
            default = "bash";
          };
          groups = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Extra groups.";
          };
        };
      }
    );
  };

  config = {
    users.mutableUsers = false;

    users.users = lib.mapAttrs (_: u: {
      isNormalUser = true;
      shell = pkgs.${u.shell};
      openssh.authorizedKeys.keys = u.sshKeys;
      extraGroups = u.groups ++ lib.optional u.admin "wheel";
    }) cfg;

    programs.zsh.enable = lib.mkIf (lib.any (u: u.shell == "zsh") (lib.attrValues cfg)) true;

    security.sudo.wheelNeedsPassword = false;
    nix.settings.trusted-users = [ "root" ] ++ admins;

    # Rex login server: who may act as which account, and where each person
    # lands when the client names no account.
    services.rex.loginServer = {
      accounts = lib.mapAttrs (_: u: {
        principals = map (l: "tailscale:${l}") u.tailscale;
      }) withTailscale;
      defaults = lib.listToAttrs (
        lib.concatLists (
          lib.mapAttrsToList (
            name: u: map (l: lib.nameValuePair "tailscale:${l}" name) u.tailscale
          ) (lib.filterAttrs (_: u: !u.shared) withTailscale)
        )
      );
    };

    assertions =
      let
        logins = lib.concatLists (
          lib.mapAttrsToList (_: u: u.tailscale) (lib.filterAttrs (_: u: !u.shared) cfg)
        );
      in
      [
        {
          assertion = lib.length logins == lib.length (lib.unique logins);
          message = "custom.users: a Tailscale login is listed on more than one non-shared account, so its default account is ambiguous.";
        }
      ];
  };
}
