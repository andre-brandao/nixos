# A Rex server on a VM, reachable over the tailnet, with ready-made sessions.
#
# Runs `rex server` as the main user at boot (upstream services.rex) and
# exposes it with Tailscale Serve on tailnet HTTPS port 7297. Only the node's
# owner (the main user's Tailscale login) is admitted. Any Rex client on the
# tailnet (laptop, phone) attaches with:
#
#   rex --server <host>.fable-company.ts.net
#   rex -S ssh://andre@<host>     same server, over SSH
#
# custom.rexServer.sessions declares sessions that are rebuilt whenever the
# server (re)starts, so their windows always run the declared commands.
# Commands run as the main user; a window with no command is a plain shell.
#
#   custom.rexServer = {
#     enable = true;
#     sessions.ops = [
#       { name = "logs"; command = "journalctl -f"; }
#       { name = "shell"; cwd = "/srv"; }
#     ];
#   };
#
# Debug: journalctl -u rex -u rex-tailscale-serve -u rex-sessions
{
  config,
  inputs,
  lib,
  pkgs,
  settings,
  ...
}:
let
  cfg = config.custom.rexServer;
  rex = lib.getExe' config.services.rex.package "rex";

  window = lib.types.submodule {
    options = {
      name = lib.mkOption { type = lib.types.str; };
      command = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Shell command to run; null opens a plain shell.";
      };
      cwd = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
      };
    };
  };

  # Flags shared by `rex new` and `rex window new` for one window.
  windowArgs =
    w:
    lib.optionals (w.cwd != null) [
      "--cwd"
      w.cwd
    ]
    ++ lib.optionals (w.command != null) [
      "--keep-open"
      "--"
      "sh"
      "-c"
      w.command
    ];

  createSession =
    name: windows:
    let
      first = lib.head windows;
    in
    ''
      if ${rex} --autostart=false ls | awk -v s=${lib.escapeShellArg name} 'NR > 1 && $1 == s { f = 1 } END { exit !f }'; then
        ${rex} --autostart=false kill ${lib.escapeShellArg name}
      fi
      ${lib.escapeShellArgs (
        [
          rex
          "--autostart=false"
          "new"
          name
          "--window"
          first.name
        ]
        ++ windowArgs first
      )}
    ''
    + lib.concatMapStrings (
      w:
      lib.escapeShellArgs (
        [
          rex
          "--autostart=false"
          "window"
          "new"
          "-s"
          name
          w.name
          "--focus=false"
        ]
        ++ windowArgs w
      )
      + "\n"
    ) (lib.tail windows);
in
{
  imports = [ inputs.rex.nixosModules.default ];

  options.custom.rexServer = {
    enable = lib.mkEnableOption "a tailnet-reachable Rex server for the main user";
    sessions = lib.mkOption {
      type = lib.types.attrsOf (lib.types.nonEmptyListOf window);
      default = { };
      description = "Sessions (name -> windows) recreated each time the server starts.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.rex = {
      enable = true;
      user = settings.username;
      group = "users";
      tailscaleServe.enable = true;
    };

    # Shells (and `rex -S ssh://`) find this server at /run/rex instead of
    # starting a separate per-login one.
    environment.sessionVariables.REX_RUNTIME_DIR = "/run/rex";

    # Rex restores saved sessions on start, but restored terminals come back
    # as plain shells, so declared sessions are rebuilt every time.
    systemd.services.rex-sessions = lib.mkIf (cfg.sessions != { }) {
      description = "Declared Rex sessions";
      wantedBy = [ "rex.service" ];
      after = [ "rex.service" ];
      partOf = [ "rex.service" ];
      path = [ pkgs.gawk ];
      # Same runtime dir as the server, so the client finds /run/rex/server.sock.
      environment = {
        XDG_RUNTIME_DIR = "/run/rex";
        REX_RUNTIME_DIR = "/run/rex";
      };
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = settings.username;
        Group = "users";
      };
      script = ''
        for _ in $(seq 30); do
          ${rex} --autostart=false server status >/dev/null 2>&1 && break
          sleep 1
        done
      ''
      + lib.concatStrings (lib.mapAttrsToList createSession cfg.sessions);
    };
  };
}
