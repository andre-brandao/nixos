# A second, shared Rex server for browser clients (the Backstage plugin).
#
# Why: as of rex 1.0.1 (checked 2026-12-07) only `rex server` accepts
# `--websocket-origin-pattern`. The login server (rex.<tailnet>.ts.net:7297)
# has no such option, so browser pages are refused there. This server runs
# beside it as one account (`dev` by default), trusts every tailnet-identified
# caller the ACLs let through, and allows the listed browser origins.
#
# The upstream module can't run `services.rex.enable` together with the login
# server (they share /run/rex), so these units are hand-written. They mirror
# its rex.service / rex-tailscale-serve.service, using their own runtime and
# state directories.
#
#   Backstage URL: https://rex.<tailnet>.ts.net:<httpsPort>
#   Terminal:      rex --server rex.<tailnet>.ts.net:<httpsPort>
#   Debug:         journalctl -u rexback -u rexback-serve
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.rexback;
  rex = config.services.rex.package;
  tailscale = lib.getExe config.services.tailscale.package;
  runtimeDir = "/run/rexback";
  stateDir = "/var/lib/rexback";
  serveSocket = "${runtimeDir}/serve.sock";
in
{
  options.custom.rexback = {
    enable = lib.mkEnableOption "a shared Rex server for browser (Backstage) clients";
    user = lib.mkOption {
      type = lib.types.str;
      default = "dev";
      description = "Account the server and every session on it run as.";
    };
    httpsPort = lib.mkOption {
      type = lib.types.port;
      default = 7298;
      description = "Tailnet HTTPS port Tailscale Serve exposes it on (login server uses 7297).";
    };
    origins = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "https://backstage.example.com" ];
      description = "Browser origins allowed to open WebSockets.";
    };
    gitAuthor = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "backstage-bot";
      };
      email = lib.mkOption {
        type = lib.types.str;
        default = "backstage-bot@developing.company";
        description = "Must not be a verified email of a real GitHub account.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.rexback = {
      description = "Rex shared server (browser clients)";
      wantedBy = [ "multi-user.target" ];
      after = [
        "network-online.target"
        "tailscaled.service"
      ];
      wants = [ "network-online.target" ];
      requires = [ "tailscaled.service" ];
      environment = {
        XDG_RUNTIME_DIR = runtimeDir;
        REX_RUNTIME_DIR = runtimeDir;
        TERMINFO_DIRS = "/run/current-system/sw/share/terminfo";
        REX_CGROUP_DELEGATED = "1";
        # Default git identity for everything run in rexback terminals (agents,
        # manual commits). Env-scoped config: dev's ~/.gitconfig and SSH
        # sessions are untouched. The Backstage Commit button overrides it with
        # GIT_AUTHOR_*/GIT_COMMITTER_* (which beat config) for the clicker.
        GIT_CONFIG_COUNT = "2";
        GIT_CONFIG_KEY_0 = "user.name";
        GIT_CONFIG_VALUE_0 = cfg.gitAuthor.name;
        GIT_CONFIG_KEY_1 = "user.email";
        GIT_CONFIG_VALUE_1 = cfg.gitAuthor.email;
      };
      # Login shell PATH for the terminals it starts.
      path = [ "/run/wrappers" "/run/current-system/sw" ];
      serviceConfig = {
        Type = "notify";
        NotifyAccess = "main";
        User = cfg.user;
        Group = "users";
        ExecStart = lib.escapeShellArgs (
          [
            (lib.getExe rex)
            "server"
            "run"
            "--listen"
            "${runtimeDir}/server.sock"
            "--state-dir"
            stateDir
            "--socket-mode"
            "0600"
            "--tailnet-allow-identified"
            "--extra-listen"
            "tailnet-serve://${serveSocket}"
            "--log-format"
            "text"
          ]
          ++ lib.concatMap (o: [
            "--websocket-origin-pattern"
            o
          ]) cfg.origins
        );
        Restart = "on-failure";
        RestartSec = "5s";
        KillMode = "mixed";
        OOMPolicy = "continue";
        Delegate = true;
        DelegateSubgroup = "server";
        StateDirectory = "rexback";
        StateDirectoryMode = "0700";
        RuntimeDirectory = "rexback";
        RuntimeDirectoryMode = "0750";
        RuntimeDirectoryPreserve = "yes";
        UMask = "0007";
      };
    };

    # Same pattern as upstream's rex-tailscale-serve: wait for tailscaled,
    # retry on failure, remove only our port on stop.
    systemd.services.rexback-serve = {
      description = "Tailscale Serve for rexback";
      wantedBy = [ "multi-user.target" ];
      after = [
        "tailscaled.service"
        "rexback.service"
      ];
      requires = [
        "tailscaled.service"
        "rexback.service"
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStartPre = "${tailscale} wait";
        ExecStart = "${tailscale} serve --bg --https=${toString cfg.httpsPort} unix:${serveSocket}";
        ExecStop = "${tailscale} serve --https=${toString cfg.httpsPort} off";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };
  };
}
