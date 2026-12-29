# Prometheus. Add a machine or app: one line in `targets` (job -> host:port).
#
# Dev/test without a rebuild: drop a JSON file in /var/lib/prometheus2/targets/
#   [{"targets": ["myapp.fable-company.ts.net:8080"], "labels": {"job": "myapp"}}]
# Prometheus picks it up within a minute.
{ ... }:
let
  tailnet = "fable-company.ts.net";
  t = host: port: "${host}.${tailnet}:${toString port}";

  targets = {
    # node exporter, on every VM importing modules/nixos/pve-vm.nix
    node = map (h: t h 9100) [
      "monitoring"
      "arr"
      "git"
      "mine"
      "vault"
      "bambuddy"
      "home-assistant"
    ];
    # built-in metrics endpoints
    traefik = map (h: t h 8082) [
      "arr"
      "git"
      "vault"
      "mine"
      "bambuddy"
      "home-assistant"
    ];
    cloudflared = [ (t "arr" 2000) ];
    # one job per app: all on host arr, so a shared job would clash on instance
    exportarr-sonarr = [ (t "arr" 9707) ];
    exportarr-radarr = [ (t "arr" 9708) ];
    exportarr-prowlarr = [ (t "arr" 9709) ];
    exportarr-bazarr = [ (t "arr" 9710) ];
    jellyfin = [ (t "arr" 8096) ]; # built-in /metrics (arr.nix)
    qbittorrent = [ (t "arr" 8090) ]; # qbittorrent-exporter (arr metrics.nix)
    minecraft = [ (t "mine" 25585) ]; # FabricExporter mod (mine/modules/mine.nix)
  };

  # json_exporter on arr (metrics.nix) reads gluetun's control API on arr's
  # localhost; one job per module. A failed probe = up == 0 = VPN API down.
  gluetunProbe = job: module: path: {
    job_name = job;
    metrics_path = "/probe";
    params.module = [ module ];
    static_configs = [ { targets = [ "http://127.0.0.1:8000${path}" ]; } ];
    relabel_configs = [
      {
        source_labels = [ "__address__" ];
        target_label = "__param_target";
      }
      {
        target_label = "__address__";
        replacement = t "arr" 7979;
      }
      {
        target_label = "instance";
        replacement = "arr";
      }
    ];
  };
in
{
  services.prometheus = {
    enable = true;
    port = 9090;
    retentionTime = "30d";
    globalConfig.scrape_interval = "30s";

    scrapeConfigs =
      map (job: {
        job_name = job;
        static_configs = [ { targets = targets.${job}; } ];
        # instance "arr" instead of "arr.fable-company.ts.net:9100"
        relabel_configs = [
          {
            source_labels = [ "__address__" ];
            regex = "([^.:]+).*";
            target_label = "instance";
          }
        ];
      }) (builtins.attrNames targets)
      ++ [
        (gluetunProbe "gluetun-ip" "publicip" "/v1/publicip/ip")
        (gluetunProbe "gluetun-port" "portforward" "/v1/portforward")
        {
          job_name = "prometheus";
          static_configs = [ { targets = [ "127.0.0.1:9090" ]; } ];
        }
        {
          job_name = "file";
          file_sd_configs = [ { files = [ "/var/lib/prometheus2/targets/*.json" ]; } ];
        }
      ];
  };

  systemd.tmpfiles.rules = [ "d /var/lib/prometheus2/targets 0755 prometheus prometheus -" ];

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 9090 ];
}
