# Grafana at http://monitoring:3000 (tailnet only), Prometheus as the
# default datasource. Dashboards below are loaded at startup:
#   - our own, written in Nix: one file each in ../dashboards (helpers in
#     ../dashboards/lib.nix). Add one: a new file there + a line below.
#   - pinned grafana.com revisions. Add one: its id, revision and hash
#     (nix-prefetch-url the download URL).
# Dashboards made in the UI are kept too.
{
  config,
  pkgs,
  lib,
  ...
}:
let
  # ../dashboards/<name>.nix -> <name>.json
  d = import ../dashboards/lib.nix { inherit lib; };
  nixDashboard = name:
    pkgs.writeText "${name}.json" (builtins.toJSON (import ../dashboards/${name}.nix { inherit d; }));

  gnet = id: rev: hash: pkgs.fetchurl {
    url = "https://grafana.com/api/dashboards/${toString id}/revisions/${toString rev}/download";
    name = "grafana-${toString id}-${toString rev}.json";
    inherit hash;
  };

  # Exportarr's own "Media Dashboard" (no maintained grafana.com one covers
  # all the apps), pinned to the exportarr release running on arr and trimmed
  # to its apps by exportarr-dashboard.jq.
  exportarr =
    pkgs.runCommand "grafana-exportarr.json"
      {
        nativeBuildInputs = [ pkgs.jq ];
        src = pkgs.fetchurl {
          url = "https://raw.githubusercontent.com/onedr0p/exportarr/v2.3.0/examples/grafana/dashboard2.json";
          hash = "sha256-8AWENIrmSGcA4NaJd422DD4qL0qqcuNTMoEWmzpxCmM=";
        };
      }
      "jq -f ${./exportarr-dashboard.jq} $src > $out";

  dashboards = {
    inherit exportarr;
    # qbittorrent-exporter's own dashboard, pinned to the exporter on arr
    qbittorrent = pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/martabal/qbittorrent-exporter/v2.0.4/grafana/dashboard.json";
      hash = "sha256-ELWjOWkf7U1JLVk/FQpQV0TYGWWPzSQqVJJUG/NAm+o=";
    };
    node-exporter-full = gnet 1860 46 "sha256-5Y3cXcU11MkB+U2pZIvD49Wue2946Y4YW86LKJlhzqM=";
    proxmox = gnet 10347 5 "sha256-rHtSUxuvD9ZWO4QZdC2AtzhDmtXbaBmqLLt7EcaFjv8=";
    traefik = gnet 17346 9 "sha256-OtMp0nNxIPMvZ6qwg/JFtVTqXE7IN4/u5xlu9ruffak=";
    cloudflared = gnet 17457 6 "sha256-d7MstCOpekh1vsuVqk+kRqUxOavyYTK6bjAtplQajuU=";

    overview = nixDashboard "overview"; # the home page
    hosts = nixDashboard "hosts";
    media = nixDashboard "media";
    minecraft = nixDashboard "minecraft";
    jellyfin = nixDashboard "jellyfin"; # watch history (replaces Jellystat)
  };

  # grafana.com exports ask for a datasource on import (${DS_PROMETHEUS});
  # file provisioning has no import step, so bind it to ours here.
  dashboardDir = pkgs.runCommand "grafana-dashboards" { } (
    "mkdir $out\n"
    + lib.concatStrings (
      lib.mapAttrsToList (name: src: "sed 's/\${DS_PROMETHEUS}/prometheus/g' ${src} > $out/${name}.json\n") dashboards
    )
  );
in
{
  sops.secrets.grafana_admin_password.owner = "grafana";
  sops.secrets.grafana_secret_key.owner = "grafana";

  # Jellyfin API key for the "Jellyfin" datasource. Jellyfin only takes it in
  # this header form, so the whole value is rendered here.
  sops.secrets.jellyfin_key = { };
  sops.templates."grafana-jellyfin-auth" = {
    owner = "grafana";
    restartUnits = [ "grafana.service" ];
    content = ''MediaBrowser Token="${config.sops.placeholder.jellyfin_key}"'';
  };

  services.grafana = {
    enable = true;
    # Infinity: HTTP/JSON datasource, for Jellyfin's API (dashboards/jellyfin.nix)
    declarativePlugins = [ pkgs.grafanaPlugins.yesoreyeram-infinity-datasource ];
    settings = {
      server = {
        http_addr = "0.0.0.0";
        http_port = 3000;
        domain = "monitoring.fable-company.ts.net";
      };
      security = {
        admin_user = "admin";
        admin_password = "$__file{${config.sops.secrets.grafana_admin_password.path}}";
        secret_key = "$__file{${config.sops.secrets.grafana_secret_key.path}}";
      };
      analytics.reporting_enabled = false;
      dashboards.default_home_dashboard_path = "${dashboardDir}/overview.json";
      # sqlite WAL: far fewer fsyncs (the pve pool's SSDs are slow at sync writes)
      database.wal = true;
    };

    provision = {
      enable = true;
      datasources.settings.datasources = [
        {
          name = "Prometheus";
          uid = "prometheus";
          type = "prometheus";
          url = "http://127.0.0.1:${toString config.services.prometheus.port}";
          isDefault = true;
        }
        {
          # Jellyfin's API on arr: /Sessions, /Items/Counts and the Playback
          # Reporting plugin's SQL endpoint (its watch history, since 2026-09).
          name = "Jellyfin";
          uid = "jellyfin";
          type = "yesoreyeram-infinity-datasource";
          jsonData = {
            allowedHosts = [ "http://arr:8096" ];
            httpHeaderName1 = "Authorization";
          };
          secureJsonData.httpHeaderValue1 = "\$__file{${config.sops.templates."grafana-jellyfin-auth".path}}";
        }
      ];
      dashboards.settings.providers = [
        {
          name = "homelab";
          folder = "Homelab";
          options.path = dashboardDir;
          allowUiUpdates = false;
        }
      ];
    };
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 3000 ];
}
