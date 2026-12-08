# Jellystat: Jellyfin playback stats, at https://arr.<tailnet>:8443
# (traefik route below, card in homepage.nix).
#
# Own port, not a /jellystat path like the other apps: the prebuilt image's
# frontend has its asset paths baked in for "/" at build time (vite `base`),
# so JS_BASE_URL only moves the API and the page loads blank.
#
# Joins the `arrflix` network from arr.nix (which also orders every container
# after that network and the media mount), so it reaches jellyfin by name.
# Jellyfin URL and API key come from the env (below), but the setup wizard
# still runs once: it only counts as configured when the DB has a user AND a
# key. So on first visit create the admin user, then enter
# http://jellyfin:8096 + any valid Jellyfin key (it is checked against
# Jellyfin). From then on the env values win over what was entered.
#
# Health checks: health.nix, with the other containers.
#
# Update: bump jellystat freely. Postgres majors need a dump/restore to
# upgrade: bump the minor only.
{ config, ... }:
let
  root = "/srv/arr";
  network = "arrflix";
  tz = config.time.timeZone;
  ph = config.sops.placeholder;
  port = 8443; # tailnet-facing HTTPS

  db = {
    user = "jellystat";
    name = "jfstat";
  };
in
{
  sops.secrets = {
    jellystat_db_password = { };
    jellystat_jwt = { };
  };

  sops.templates."jellystat-db.env" = {
    restartUnits = [ "podman-jellystat-db.service" ];
    content = "POSTGRES_PASSWORD=${ph.jellystat_db_password}\n";
  };
  sops.templates."jellystat.env" = {
    restartUnits = [ "podman-jellystat.service" ];
    content = ''
      POSTGRES_PASSWORD=${ph.jellystat_db_password}
      JWT_SECRET=${ph.jellystat_jwt}
      JF_API_KEY=${ph.jellyfin_key}
    '';
  };

  systemd.tmpfiles.rules = [
    "d ${root}/jellystat 0755 1000 1000 -"
    "d ${root}/jellystat-db 0700 - - -" # postgres chowns it to its own uid
  ];

  virtualisation.oci-containers.containers = {
    jellystat-db = {
      image = "docker.io/library/postgres:17.12-alpine";
      networks = [ network ];
      environment = {
        POSTGRES_USER = db.user;
        POSTGRES_DB = db.name;
        TZ = tz;
      };
      environmentFiles = [ config.sops.templates."jellystat-db.env".path ];
      volumes = [ "${root}/jellystat-db:/var/lib/postgresql/data" ];
    };

    jellystat = {
      image = "docker.io/cyfershepard/jellystat:1.1.12";
      networks = [ network ];
      dependsOn = [ "jellystat-db" ];
      ports = [ "127.0.0.1:3001:3000" ]; # homepage holds host :3000
      environment = {
        TZ = tz;
        POSTGRES_USER = db.user;
        POSTGRES_DB = db.name;
        POSTGRES_IP = "jellystat-db";
        POSTGRES_PORT = "5432";
        # Undocumented: override the Jellyfin URL/key saved in the DB
        # (backend/classes/config.js). Key: jellyfin_key, shared with homepage.
        JF_HOST = "http://jellyfin:8096";
      };
      environmentFiles = [ config.sops.templates."jellystat.env".path ];
      volumes = [ "${root}/jellystat:/app/backend/backup-data" ];
    };
  };

  # Same tailscale cert as the :443 tailnet routers (traefik.nix).
  services.traefik = {
    staticConfigOptions.entryPoints.jellystat.address = ":${toString port}";
    dynamicConfigOptions.http = {
      routers.jellystat = {
        rule = "Host(`arr.fable-company.ts.net`)";
        entryPoints = [ "jellystat" ];
        service = "jellystat";
        tls.certResolver = "vpnresolver";
      };
      services.jellystat.loadBalancer.servers = [ { url = "http://127.0.0.1:3001"; } ];
    };
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ port ];
}
