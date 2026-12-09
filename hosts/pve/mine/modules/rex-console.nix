# Minecraft console in Rex (modules/nixos/rex-server.nix).
#
# nix-minecraft runs the server inside tmux (socket /run/minecraft/<name>.sock,
# group minecraft, mode 0660), as a systemd service. Rex only attaches to it,
# so restarting or updating Rex never stops the game.
#
# The `minecraft` session has two windows:
#   console  attached to the server's tmux; reattaches when the server restarts
#   files    a shell in the server's data dir
#
# Attach:   rex --server mine.fable-company.ts.net   (or rex -S ssh://andre@mine)
# Recreate: sudo systemctl restart rex-sessions
# Plain:    mc-console   (from any shell on mine)
{
  config,
  lib,
  pkgs,
  settings,
  ...
}:
let
  mc = config.services.minecraft-servers;
  # The one enabled server; the console follows it across version upgrades.
  server = lib.head (lib.attrNames (lib.filterAttrs (_: s: s.enable) mc.servers));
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
  users.users.${settings.username}.extraGroups = [ "minecraft" ];

  environment.systemPackages = [ mc-console ];

  custom.rexServer = {
    enable = true;
    sessions.minecraft = [
      {
        name = "console";
        command = lib.getExe mc-console;
      }
      {
        name = "files";
        cwd = "${mc.dataDir}/${server}";
      }
    ];
  };
}
