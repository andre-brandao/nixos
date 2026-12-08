# Extra Prometheus endpoints on arr, scraped by the monitoring VM over the
# tailnet (hosts/pve/monitoring/modules/prometheus.nix). Exportarr has its own
# file; Jellyfin's built-in /metrics is switched on in arr.nix.
#
#   :8090  qbittorrent-exporter   speeds, torrent states, ratio
#   :7979  json_exporter          gluetun control API -> VPN exit IP and the
#                                 forwarded port (0 or a failed scrape = alert)
#
# Both listen on the host and are opened on tailscale0 only.
{
  config,
  pkgs,
  ...
}:
let
  qbitExporterPort = 8090;
  jsonExporterPort = 7979;

  # Turns gluetun's JSON (http://127.0.0.1:8000/v1/...) into metrics. Which
  # module and URL to use comes from the prometheus scrape config (/probe).
  jsonExporterConfig = (pkgs.formats.yaml { }).generate "json-exporter.yml" {
    modules = {
      publicip.metrics = [
        {
          name = "gluetun_vpn";
          help = "VPN exit IP and location (value is always 1)";
          type = "object";
          path = "{ @ }";
          labels = {
            public_ip = "{ .public_ip }";
            country = "{ .country }";
            city = "{ .city }";
          };
          values.info = 1; # -> gluetun_vpn_info
        }
      ];
      portforward.metrics = [
        {
          name = "gluetun_forwarded_port";
          help = "Port forwarded through the VPN (0 = none)";
          path = "{ .port }";
        }
      ];
    };
  };
in
{
  # ---- qBittorrent ----
  # Host network so the firewall applies to its port (podman-published ports
  # bypass it), and it reaches qbittorrent on gluetun's published 127.0.0.1.
  sops.templates."qbittorrent-exporter.env" = {
    restartUnits = [ "podman-qbittorrent-exporter.service" ];
    content = "QBITTORRENT_PASSWORD=${config.sops.placeholder.qbit_password}\n";
  };

  virtualisation.oci-containers.containers.qbittorrent-exporter = {
    image = "ghcr.io/martabal/qbittorrent-exporter:v2.0.4";
    extraOptions = [ "--network=host" ];
    environment = {
      QBITTORRENT_BASE_URL = "http://127.0.0.1:5656";
      QBITTORRENT_USERNAME = "admin";
      # qBittorrent >= 5.2 names its session cookie after the WebUI port; the
      # exporter's default ("SID") gets 403 on every call after login.
      QBITTORRENT_COOKIE_NAME = "QBT_SID_5656";
      EXPORTER_PORT = toString qbitExporterPort;
      LOG_LEVEL = "WARN";
    };
    environmentFiles = [ config.sops.templates."qbittorrent-exporter.env".path ];
  };

  # ---- gluetun (VPN) ----
  services.prometheus.exporters.json = {
    enable = true;
    port = jsonExporterPort;
    configFile = jsonExporterConfig;
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [
    qbitExporterPort
    jsonExporterPort
  ];
}
