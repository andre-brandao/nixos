# Remote-managed (token) Cloudflare tunnel, same tunnel as the old VM.
# Runs on the host network, so in the Cloudflare dashboard the public
# hostnames must point at http://localhost:81 (or https://localhost:444 with
# "No TLS Verify") instead of the old compose name `traefik`.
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
