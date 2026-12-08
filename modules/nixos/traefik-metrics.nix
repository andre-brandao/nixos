# Traefik's built-in Prometheus metrics on :8082, tailnet only, on any host
# that runs Traefik. Scraped by hosts/pve/monitoring (job "traefik").
# Routers stay on their own entrypoints: every host either lists them per
# router or marks web/websecure `asDefault`.
{ config, lib, ... }:
lib.mkIf config.services.traefik.enable {
  services.traefik.staticConfigOptions = {
    entryPoints.metrics.address = ":8082";
    metrics.prometheus = {
      entryPoint = "metrics";
      addRoutersLabels = true;
      addServicesLabels = true;
    };
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 8082 ];
}
