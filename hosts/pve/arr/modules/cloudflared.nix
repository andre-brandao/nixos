# Remote-managed (token) Cloudflare tunnel `arr` on the Hobby account.
# Runs on the host network; the tunnel (terraform/cloudflare) sends all of
# *.cinelist.net to traefik on https://localhost:444, which does the routing.
{ config, ... }:
{
  # built-in metrics, tailnet only (scraped by hosts/pve/monitoring)
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 2000 ];

  sops.secrets.cf_tunnel_token = { };
  sops.templates."cloudflared.env" = {
    restartUnits = [ "podman-cloudflared.service" ];
    content = "TUNNEL_TOKEN=${config.sops.placeholder.cf_tunnel_token}\n";
  };

  virtualisation.oci-containers.containers.cloudflared = {
    image = "docker.io/cloudflare/cloudflared:2026.12.0";
    extraOptions = [ "--network=host" ];
    cmd = [
      "tunnel"
      "--no-autoupdate"
      "--metrics"
      "0.0.0.0:2000"
      "run"
    ];
    environmentFiles = [ config.sops.templates."cloudflared.env".path ];
  };
}
