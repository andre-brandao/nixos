# Minecraft tmux console in Rex, for andre.
#
# nix-minecraft runs the server inside tmux (socket /run/minecraft/<name>.sock,
# group minecraft, mode 0660), as a systemd service. Rex only attaches to it,
# so restarting or updating Rex never stops the game.
#
# andre's Rex server runs at boot (linger), and a `minecraft` session is
# created in it with two windows:
#   console  attached to the server's tmux; reattaches when the server restarts
#   files    a shell in the server's data dir
#
# Attach:   rex -S ssh://andre@mine      (then pick the `minecraft` session)
# Recreate: systemctl --user restart rex-minecraft-session
# Plain:    mc-console   (from any shell on mine)
{
  config,
  inputs,
  lib,
  pkgs,
  settings,
  ...
}:
let
  user = settings.username;
  rex = lib.getExe' inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.default "rex";
  mc = config.services.minecraft-servers;
  # The one enabled server; the console follows it across version upgrades.
  server = lib.head (lib.attrNames (lib.filterAttrs (_: s: s.enable) mc.servers));
  serverDir = "${mc.dataDir}/${server}";
  sock = mc.servers.${server}.managementSystem.tmux.socketPath server;

  mc-console = pkgs.writeShellApplication {
    name = "mc-console";
    runtimeInputs = [ pkgs.tmux ];
    text = ''
      # Detach (C-b d) drops back here; Enter reattaches.
      while true; do
        if tmux -S ${sock} has-session 2>/dev/null; then
          tmux -S ${sock} attach || true
          read -r -p "detached from ${server}; Enter to reattach "
        else
          echo "waiting for minecraft-server-${server} (no tmux at ${sock})..."
          sleep 5
        fi
      done
    '';
  };
in
{
  # Attach to the tmux socket (0660 minecraft:minecraft).
  users.users.${user} = {
    extraGroups = [ "minecraft" ];
    # Start andre's user services (the Rex server below) at boot.
    linger = true;
  };

  environment.systemPackages = [ mc-console ];

  # systemd holds andre's Rex socket (the path `rex -S ssh://andre@mine`
  # connects to), so a client always finds a server and never autostarts its
  # own temporary (--exit-empty) one that would take the socket from us.
  # Modelled on the rex flake's nixos-module.nix (services.rex.socketActivation).
  systemd.user.sockets.rex-server = {
    description = "Rex server socket";
    wantedBy = [ "sockets.target" ];
    unitConfig.ConditionUser = user;
    listenStreams = [ "%t/rex/server.sock" ];
    socketConfig = {
      SocketMode = "0600";
      DirectoryMode = "0700";
      RemoveOnStop = true;
    };
  };

  systemd.user.services = {
    # Also started at boot (not only on first connection), so the minecraft
    # session exists before anyone attaches.
    rex-server = {
      description = "Rex server";
      wantedBy = [ "default.target" ];
      requires = [ "rex-server.socket" ];
      after = [ "rex-server.socket" ];
      unitConfig.ConditionUser = user;
      serviceConfig = {
        # The server adopts the systemd socket whose path matches --listen.
        ExecStart = "${rex} server run --listen unix://%t/rex/server.sock";
        Type = "notify";
        NotifyAccess = "main";
        Restart = "on-failure";
        RestartSec = "5s";
        # Shells and programs in Rex terminals live in a delegated subgroup,
        # like the rex module's system service.
        KillMode = "mixed";
        Delegate = true;
        DelegateSubgroup = "server";
        OOMPolicy = "continue";
      };
    };

    # Re-runs whenever rex-server (re)starts, so the session comes back.
    rex-minecraft-session = {
      description = "Rex session for the Minecraft console";
      wantedBy = [ "rex-server.service" ];
      after = [ "rex-server.service" ];
      partOf = [ "rex-server.service" ];
      unitConfig.ConditionUser = user;
      path = [ pkgs.gawk ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        for _ in $(seq 30); do
          ${rex} --autostart=false server status >/dev/null 2>&1 && break
          sleep 1
        done

        # Rex restores saved sessions on start, but a restored terminal gets a
        # plain shell instead of mc-console, so always rebuild this one. Only
        # Rex windows close; the game keeps running in its own tmux.
        if ${rex} --autostart=false ls | awk 'NR > 1 && $1 == "minecraft" { found = 1 } END { exit !found }'; then
          ${rex} --autostart=false kill minecraft
        fi

        ${rex} --autostart=false new minecraft --window console --keep-open \
          --shell=none -- ${lib.getExe mc-console}
        ${rex} --autostart=false window new -s minecraft files --focus=false \
          --cwd ${serverDir}
      '';
    };
  };
}
