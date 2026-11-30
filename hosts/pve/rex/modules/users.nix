# Declarative users for rex. Accounts are fully managed here (mutableUsers =
# false): no passwords, SSH keys only.
#
#   admin = true  -> wheel, passwordless sudo, nix trusted-users
#   rex   = true  -> member of the `rex` group, i.e. can attach to the shared
#                    Rex server. Sessions run as `dev`, which has sudo, so
#                    this is effectively root; it defaults to `admin` for that reason.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.users;
  admins = lib.attrNames (lib.filterAttrs (_: u: u.admin) cfg);
in
{
  options.custom.users = lib.mkOption {
    default = { };
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        {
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
            rex = lib.mkOption {
              type = lib.types.bool;
              default = config.admin;
              defaultText = lib.literalExpression "admin";
              description = "Allow attaching to the shared Rex server (sessions run as dev, a sudoer).";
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
      )
    );
  };

  config = {
    users.mutableUsers = false;

    users.users = lib.mapAttrs (_: u: {
      isNormalUser = true;
      shell = pkgs.${u.shell};
      openssh.authorizedKeys.keys = u.sshKeys;
      extraGroups = u.groups ++ lib.optional u.admin "wheel" ++ lib.optional u.rex "rex";
    }) cfg;

    programs.zsh.enable = lib.mkIf (lib.any (u: u.shell == "zsh") (lib.attrValues cfg)) true;

    security.sudo.wheelNeedsPassword = false;
    nix.settings.trusted-users = [ "root" ] ++ admins;

    assertions = lib.mapAttrsToList (name: u: {
      assertion = u.rex -> u.admin;
      message = "custom.users.${name}: rex = true without admin grants root via the shared Rex server (sessions run as dev, a sudoer).";
    }) cfg;
  };
}
