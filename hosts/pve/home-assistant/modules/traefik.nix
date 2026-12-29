# https://home-assistant.<tailnet> -> home-assistant (tailscale cert).
{ config, pkgs, ... }:
{
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [
    80
    443
  ];

  services.tailscale.permitCertUid = "traefik";
  # traefik fetches the tailscale cert once at startup; wait for tailscaled
  systemd.services.traefik = {
    after = [ "tailscaled.service" ];
    wants = [ "tailscaled.service" ];
    serviceConfig.ExecStartPre = [
      "${pkgs.bash}/bin/bash -c 'until ${config.services.tailscale.package}/bin/tailscale status --peers=false >/dev/null 2>&1; do sleep 1; done'"
    ];
  };

  services.traefik = {
    enable = true;

    staticConfigOptions = {
      entryPoints = {
        web = {
          address = ":80";
          http.redirections.entrypoint = {
            to = "websecure";
            scheme = "https";
          };
        };
        websecure.address = ":443";
      };
      certificatesResolvers.vpnresolver.tailscale = { };
      log.level = "INFO";
    };

    dynamicConfigOptions.http = {
      routers.home-assistant = {
        rule = "Host(`home-assistant.fable-company.ts.net`)";
        entryPoints = [ "websecure" ];
        service = "home-assistant";
        tls.certResolver = "vpnresolver";
      };
      services.home-assistant.loadBalancer.servers = [ { url = "http://127.0.0.1:8123"; } ];
    };
  };
}
