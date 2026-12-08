# Two faces:
#   tailnet  :80/:443  https://arr.<tailnet>/<app>      (tailscale certs)
#   public   :444      https://<sub>.cinelist.net        (wildcard cert, cloudflare DNS-01)
#
# Public: each name in ../public-hosts.json gets a CNAME to the tunnel
# (terraform/cloudflare) and a router here, both from that one file.
# :444 is not opened in the firewall; cloudflared runs on this host.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  tailnet = "arr.fable-company.ts.net";
  domain = "cinelist.net";

  # path-prefixed apps on the tailnet host (the apps themselves use the URL base)
  tailnetApps = {
    prowlarr = 9696;
    sonarr = 8989;
    radarr = 7878;
    bazarr = 6767;
    qui = 7476;
  };

  tailnetRouter = prefix: {
    rule = "Host(`${tailnet}`) && PathPrefix(`/${prefix}`)";
    entryPoints = [ "websecure" ];
    service = prefix;
    tls.certResolver = "vpnresolver";
  };
  local = port: { loadBalancer.servers = [ { url = "http://127.0.0.1:${toString port}"; } ]; };

  # public subdomain of `domain` -> local port (gaspar = jellyfin, request = seerr).
  # Shared with terraform/cloudflare, which creates one CNAME per entry.
  public = lib.importJSON ../public-hosts.json;
in
{
  networking.firewall.allowedTCPPorts = [
    80
    443
  ];

  sops.secrets.cf_api_token = { };
  sops.templates."traefik.env" = {
    restartUnits = [ "traefik.service" ];
    content = ''
      CF_API_EMAIL=eu+cloudflare@andrebrandao.dev
      CF_DNS_API_TOKEN=${config.sops.placeholder.cf_api_token}
    '';
  };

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
    environmentFiles = [ config.sops.templates."traefik.env".path ];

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
        # cloudflared -> traefik. Every router here gets one wildcard cert.
        websecure-external = {
          address = ":444";
          http.tls = {
            certResolver = "cloudflare";
            domains = [
              {
                main = domain;
                sans = [ "*.${domain}" ];
              }
            ];
          };
        };
      };

      certificatesResolvers = {
        vpnresolver.tailscale = { };
        cloudflare.acme = {
          email = "eu+cloudflare@andrebrandao.dev";
          storage = "${config.services.traefik.dataDir}/acme.json";
          dnsChallenge = {
            provider = "cloudflare";
            resolvers = [
              "1.1.1.1:53"
              "1.0.0.1:53"
            ];
          };
        };
      };

      log = {
        level = "INFO";
        filePath = "${config.services.traefik.dataDir}/traefik.log";
        format = "json";
      };
      accessLog.filePath = "${config.services.traefik.dataDir}/access.log";

      api.dashboard = true;
      api.basePath = "/traefik";
    };

    dynamicConfigOptions.http = {
      middlewares = {
        qbit-redirect.redirectRegex = {
          regex = "^(.*)/qbit$";
          replacement = "\${1}/qbit/";
          permanent = true;
        };
        qbit-strip.stripPrefix = {
          prefixes = [ "/qbit" ];
          forceSlash = true;
        };
      };

      routers =
        lib.mapAttrs (name: _: tailnetRouter name) tailnetApps
        // {
          qbittorrent = tailnetRouter "qbit" // {
            service = "qbittorrent";
            middlewares = [
              "qbit-redirect"
              "qbit-strip"
            ];
          };
          api = tailnetRouter "traefik" // {
            service = "api@internal";
          };
          homepage = {
            rule = "Host(`${tailnet}`)";
            entryPoints = [ "websecure" ];
            service = "homepage";
            tls.certResolver = "vpnresolver";
          };
        }
        // lib.mapAttrs' (
          sub: _:
          lib.nameValuePair "public-${sub}" {
            # /metrics: jellyfin's Prometheus endpoint stays private (404 here)
            rule = "Host(`${sub}.${domain}`) && !PathPrefix(`/metrics`)";
            entryPoints = [ "websecure-external" ];
            service = "public-${sub}";
            tls = { }; # cert from the entrypoint
          }
        ) public;

      services =
        lib.mapAttrs (_: local) tailnetApps
        // lib.mapAttrs' (sub: port: lib.nameValuePair "public-${sub}" (local port)) public
        // {
          qbittorrent = local 5656;
          homepage = local 3000; # homepage container (modules/homepage.nix)
        };
    };
  };
}
