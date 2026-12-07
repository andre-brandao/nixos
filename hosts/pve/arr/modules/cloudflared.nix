# Remote-managed (token) Cloudflare tunnel `arr` on the Hobby account.
# Runs on the host network; the tunnel (terraform/cloudflare) sends all of
# *.cinelist.net to traefik on https://localhost:444, which does the routing.
{ config, ... }:
{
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
      "127.0.0.1:2000"
      "run"
    ];
    environmentFiles = [ config.sops.templates."cloudflared.env".path ];
  };
}
