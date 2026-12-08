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
    ];
    # built-in metrics endpoints
    traefik = map (h: t h 8082) [
      "arr"
      "git"
      "vault"
      "mine"
    ];
    cloudflared = [ (t "arr" 2000) ];
    # one job per app: all on host arr, so a shared job would clash on instance
    exportarr-sonarr = [ (t "arr" 9707) ];
    exportarr-radarr = [ (t "arr" 9708) ];
    exportarr-prowlarr = [ (t "arr" 9709) ];
    exportarr-bazarr = [ (t "arr" 9710) ];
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
