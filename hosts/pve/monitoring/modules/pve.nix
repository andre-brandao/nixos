# Proxmox hypervisor: prometheus-pve-exporter runs here and reads the PVE API
# with the read-only homepage@pve token (PVEAuditor on /), so nothing is
# installed on the host. Gives node CPU/memory/uptime, every VM/LXC (up,
# CPU, memory, disk, network) and storage pool usage.
# Grafana dashboard: import 10347 ("Proxmox via Prometheus").
{ config, ... }:
let
  port = config.services.prometheus.exporters.pve.port; # 9221
in
{
  services.prometheus.exporters.pve = {
    enable = true;
    listenAddress = "127.0.0.1";
    environmentFile = config.sops.templates."pve-exporter.env".path;
  };

  sops.secrets.pve_token_name = { };
  sops.secrets.pve_token_value = { };
  sops.templates."pve-exporter.env" = {
    restartUnits = [ "prometheus-pve-exporter.service" ];
    content = ''
      PVE_USER=homepage@pve
      PVE_TOKEN_NAME=${config.sops.placeholder.pve_token_name}
      PVE_TOKEN_VALUE=${config.sops.placeholder.pve_token_value}
      PVE_VERIFY_SSL=false
    '';
  };

  services.prometheus.scrapeConfigs = [
    {
      job_name = "pve";
      metrics_path = "/pve";
      params = {
        module = [ "default" ];
        cluster = [ "1" ];
        node = [ "1" ];
      };
      static_configs = [ { targets = [ "pve.fable-company.ts.net" ]; } ];
      relabel_configs = [
        {
          source_labels = [ "__address__" ];
          target_label = "__param_target";
        }
        {
          target_label = "instance";
          replacement = "pve";
        }
        {
          target_label = "__address__";
          replacement = "127.0.0.1:${toString port}";
        }
      ];
    }
  ];
}
