# Grafana at http://monitoring:3000 (tailnet only), Prometheus as the
# default datasource. Dashboards: import or build them in the UI.
{ config, ... }:
{
  sops.secrets.grafana_admin_password.owner = "grafana";
  sops.secrets.grafana_secret_key.owner = "grafana";

  services.grafana = {
    enable = true;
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
      ];
    };
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 3000 ];
}
