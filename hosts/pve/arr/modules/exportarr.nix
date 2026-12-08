# Exportarr: Prometheus metrics for the *arr apps (queue, missing, disk,
# indexer health), scraped by the monitoring VM over the tailnet
# (hosts/pve/monitoring/modules/prometheus.nix, jobs exportarr-<app>).
#
# Native NixOS exporters, not containers: they reach the apps on their
# 127.0.0.1 ports (with URL base), and the ports are opened on tailscale0 only.
# API keys come from the same sops secrets the apps use (arr.nix), passed in
# as systemd credentials.
{ config, lib, ... }:
let
  # app -> app port, exporter port
  apps = {
    sonarr = {
      app = 8989;
      port = 9707;
    };
    radarr = {
      app = 7878;
      port = 9708;
    };
    prowlarr = {
      app = 9696;
      port = 9709;
    };
    bazarr = {
      app = 6767;
      port = 9710;
    };
  };
in
{
  services.prometheus.exporters = lib.mapAttrs' (
    name: p:
    lib.nameValuePair "exportarr-${name}" {
      enable = true;
      inherit (p) port;
      url = "http://127.0.0.1:${toString p.app}/${name}";
      apiKeyFile = config.sops.secrets."${name}_key".path;
    }
  ) apps;

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = lib.mapAttrsToList (
    _: p: p.port
  ) apps;
}
