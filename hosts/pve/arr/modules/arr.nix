# The media apps, as pinned podman containers.
#
# All share the `arrflix` podman network under their old compose names, so the
# connections saved inside the apps (sonarr -> gluetun:5656, prowlarr ->
# sonarr:8989, seerr -> jellyfin:8096, ...) keep working unchanged.
# Web UIs are published on 127.0.0.1 only and reached through traefik on the
# tailnet; jellyfin and seerr are also published on the LAN.
#
# Paths (TRaSH layout): sonarr/radarr see the whole share as /media, so
# imports from /media/downloads/completed are hardlinks and the recycle bin
# (/media/.recycle) is a rename. qbittorrent keeps its own view
# (/data/completed); sonarr/radarr translate it with a remote path mapping
# (gluetun /data/completed/ -> /media/downloads/completed/) set in the apps.
# Root folders: /media/movies, /media/tvshows, /media/anime (anime series;
# jellyfin "Anime" library on /data/anime).
#
# Update: bump a tag below, rebuild. Check release notes first for jellyfin and
# seerr: their database migrations are one-way.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  root = "/srv/arr";
  media = "/mnt/media";
  assets = ../assets;
  tz = config.time.timeZone;
  network = "arrflix";

  # "Allowed Hosts" (Host-header filter): the Traefik tailnet host (keeps the
  # Host header) and the container name, which seerr, bazarr, unpackerr and
  # prowlarr app sync use on the podman network. The *arrs always allow
  # localhost/127.0.0.1 (homepage, exportarr, health, recyclarr); bazarr does not.
  allowedHosts = name: [
    name
    "arr.fable-company.ts.net"
  ];
  arrAllowedHosts = name: builtins.concatStringsSep "," (allowedHosts name);

  lsio = {
    PUID = "1000";
    PGID = "1000";
    TZ = tz;
  };

  images = {
    gluetun = "docker.io/qmcgaw/gluetun:v3.41.3";
    qbittorrent = "lscr.io/linuxserver/qbittorrent:5.3.1_v2.1.3-ls492";
    qui = "ghcr.io/autobrr/qui:v1.37.0"; # DB is past v1.23 schema: never pin older than the data
    prowlarr = "lscr.io/linuxserver/prowlarr:3.1.0.5799-ls171";
    sonarr = "lscr.io/linuxserver/sonarr:4.0.20.3014-ls8";
    radarr = "lscr.io/linuxserver/radarr:7.0.3.10918-ls330";
    # Development build: 1.6.2 can't search legendas.net (sends search params
    # in a GET body; fixed only in 1.6.3 betas). Move to the 1.6.3 stable tag
    # when it ships. DB migrations are one-way; 1.6.2 backup in
    # /srv/arr/bazarr/backup (bazarr_backup_v1.6.2_2026.12.09_*.zip).
    bazarr = "lscr.io/linuxserver/bazarr:development-v1.6.3-beta.52-ls48";
    jellyfin = "lscr.io/linuxserver/jellyfin:12.4ubu2604-ls62";
    # Jellyseerr was renamed Seerr; it migrates the old jellyseerr config on first start.
    seerr = "ghcr.io/seerr-team/seerr:v3.5.2";
    unpackerr = "docker.io/golift/unpackerr:v1.1.0";
  };

  apps = [
    "qbittorrent"
    "qui"
    "prowlarr"
    "sonarr"
    "radarr"
    "bazarr"
    "jellyfin"
    "seerr"
  ];

  # Secrets -> one env file per container.
  envFile = name: content: {
    sops.templates."${name}.env" = {
      inherit content;
      restartUnits = [ "podman-${name}.service" ];
    };
  };
  ph = config.sops.placeholder;
in
lib.mkMerge [
  {
    # Jellyfin's Prometheus /metrics (scraped by the monitoring VM). Only a
    # system.xml setting, no env var: flip it before each start. Kept off the
    # public gaspar.cinelist.net router in traefik.nix.
    systemd.services.podman-jellyfin.preStart = ''
      f=${root}/jellyfin/system.xml
      if [ -f "$f" ]; then
        ${lib.getExe pkgs.gnused} -i 's|<EnableMetrics>false</EnableMetrics>|<EnableMetrics>true</EnableMetrics>|' "$f"
      fi
    '';
  }

  {
    sops.secrets = lib.genAttrs [
      "openvpn_user"
      "openvpn_password"
      "prowlarr_key"
      "sonarr_key"
      "radarr_key"
      "bazarr_key"
    ] (_: { });

    systemd.tmpfiles.rules = map (a: "d ${root}/${a} 0755 1000 1000 -") apps;

    virtualisation.oci-containers.backend = "podman";
    virtualisation.oci-containers.containers = {
      # ---- VPN: qbittorrent lives in this container's network namespace ----
      gluetun = {
        image = images.gluetun;
        networks = [ network ];
        capabilities.NET_ADMIN = true;
        devices = [ "/dev/net/tun:/dev/net/tun" ];
        ports = [
          "127.0.0.1:8000:8000" # control API (homepage widget)
          "127.0.0.1:5656:5656" # qbittorrent web UI
        ];
        environment = {
          VPN_SERVICE_PROVIDER = "protonvpn";
          SERVER_COUNTRIES = "Brazil";
          # ProtonVPN NAT-PMP port forwarding (needs the +pmp username suffix,
          # added in the gluetun.env template). Only P2P servers are picked,
          # and each forwarded port is pushed into qbittorrent through its
          # API (localhost auth bypass is on in qBittorrent.conf).
          VPN_PORT_FORWARDING = "on";
          VPN_PORT_FORWARDING_PROVIDER = "protonvpn";
          PORT_FORWARD_ONLY = "on";
          VPN_PORT_FORWARDING_UP_COMMAND = ''/bin/sh -c 'wget -O- --retry-connrefused --post-data "json={\"listen_port\":{{PORT}}}" http://127.0.0.1:5656/api/v2/app/setPreferences 2>&1' '';
          # HTTP proxy through the tunnel for other containers (prowlarr's
          # indexer proxy: http://gluetun:8888). Not published on the host;
          # only reachable on the arrflix podman network.
          HTTPPROXY = "on";
          HTTPPROXY_LISTENING_ADDRESS = ":8888";
          HTTPPROXY_STEALTH = "on"; # don't add Via/X-Forwarded-For headers
          TZ = tz;
        };
        environmentFiles = [ config.sops.templates."gluetun.env".path ];
        # Started = healthy, so qbittorrent never runs without the tunnel.
        # The image is OCI-format, which drops the Dockerfile HEALTHCHECK, so
        # it is repeated here (same command/timings as upstream's Dockerfile).
        podman.sdnotify = "healthy";
        extraOptions = [
          "--health-cmd=/gluetun-entrypoint healthcheck"
          "--health-interval=5s"
          "--health-timeout=5s"
          "--health-start-period=10s"
          "--health-retries=3"
        ];
      };

      qbittorrent = {
        image = images.qbittorrent;
        dependsOn = [ "gluetun" ];
        extraOptions = [ "--network=container:gluetun" ];
        # No TORRENTING_PORT: the lsio image passes it as --torrenting-port,
        # which overwrites the VPN forwarded port on every start.
        environment = lsio // {
          WEBUI_PORT = "5656";
        };
        volumes = [
          "${root}/qbittorrent:/config"
          "${media}/downloads/completed:/data/completed"
          "${media}/downloads/incomplete:/data/incomplete"
        ];
      };

      qui = {
        image = images.qui;
        networks = [ network ];
        ports = [ "127.0.0.1:7476:7476" ];
        environment.QUI__BASE_URL = "/qui/";
        volumes = [ "${root}/qui:/config" ];
      };

      # ---- *arr ----
      prowlarr = {
        image = images.prowlarr;
        networks = [ network ];
        ports = [ "127.0.0.1:9696:9696" ];
        environment = lsio // {
          PROWLARR__PORT = "9696";
          PROWLARR__SERVER__URLBASE = "/prowlarr";
          PROWLARR__SERVER__ALLOWEDHOSTS = arrAllowedHosts "prowlarr";
          PROWLARR__LOG__LEVEL = "info";
          PROWLARR__AUTH__AUTHENTICATION_REQUIRED = "false";
        };
        environmentFiles = [ config.sops.templates."prowlarr.env".path ];
        volumes = [ "${root}/prowlarr:/config" ];
      };

      sonarr = {
        image = images.sonarr;
        networks = [ network ];
        ports = [ "127.0.0.1:8989:8989" ];
        environment = lsio // {
          SONARR__PORT = "8989";
          SONARR__SERVER__URLBASE = "/sonarr";
          SONARR__SERVER__ALLOWEDHOSTS = arrAllowedHosts "sonarr";
          SONARR__LOG__LEVEL = "info";
          SONARR__AUTH__AUTHENTICATION_REQUIRED = "false";
        };
        environmentFiles = [ config.sops.templates."sonarr.env".path ];
        volumes = [
          "${root}/sonarr:/config"
          "${media}:/media" # one mount: hardlinked imports, instant recycle bin
        ];
      };

      radarr = {
        image = images.radarr;
        networks = [ network ];
        ports = [ "127.0.0.1:7878:7878" ];
        environment = lsio // {
          RADARR__PORT = "7878";
          RADARR__SERVER__URLBASE = "/radarr";
          RADARR__SERVER__ALLOWEDHOSTS = arrAllowedHosts "radarr";
          RADARR__LOG__LEVEL = "info";
          RADARR__AUTH__AUTHENTICATION_REQUIRED = "false";
        };
        environmentFiles = [ config.sops.templates."radarr.env".path ];
        volumes = [
          "${root}/radarr:/config"
          "${media}:/media" # one mount: hardlinked imports, instant recycle bin
        ];
      };

      bazarr = {
        image = images.bazarr;
        networks = [ network ];
        ports = [ "127.0.0.1:6767:6767" ];
        environment = lsio // {
          BAZARR__PORT = "6767";
          BAZARR__SERVER__URLBASE = "/bazarr";
          BAZARR__LOG__LEVEL = "info";
          # bazarr's config is dynaconf: env overrides use the DYNACONF_ prefix and take a list
          DYNACONF_GENERAL__ALLOWED_HOSTS = builtins.toJSON (
            allowedHosts "bazarr"
            ++ [
              "localhost"
              "127.0.0.1"
            ]
          );
        };
        environmentFiles = [ config.sops.templates."bazarr.env".path ];
        volumes = [
          "${root}/bazarr:/config"
          # same paths sonarr/radarr report, so no bazarr path mappings
          "${media}/tvshows:/media/tvshows"
          "${media}/anime:/media/anime"
          "${media}/movies:/media/movies"
        ];
      };

      # ---- Jellyfin ("gaspar") + requests ----
      jellyfin = {
        image = images.jellyfin;
        networks = [ network ];
        ports = [
          "8096:8096"
          "7359:7359/udp" # client discovery
          "1900:1900/udp" # DLNA
        ];
        environment = lsio;
        volumes = [
          "${root}/jellyfin:/config"
          "${media}/tvshows:/data/tvshows"
          "${media}/anime:/data/anime"
          "${media}/movies:/data/movies"
          "${assets}/intro:/custom/intro:ro"
          # Logo: the web client loads these by content-hashed name (header logo
          # = banner-light, via the main CSS). If an update changes an image, its
          # name changes and the logo silently falls back to the default; find
          # the new names with:
          #   podman exec jellyfin ls /usr/share/jellyfin/web | grep -E 'banner|icon-transparent'
          "${assets}/img/banner-light.png:/usr/share/jellyfin/web/banner-light.b113d4d1c6c07fcb73f0.png:ro"
          "${assets}/img/banner-dark.png:/usr/share/jellyfin/web/banner-dark.31011bc0c5e6acb07879.png:ro"
          "${assets}/img/icon-transparent.png:/usr/share/jellyfin/web/icon-transparent.baba78f2a106d9baee83.png:ro"
        ];
        # Transcode segments in RAM, not on the slow pve SSD pool (PLAN.md
        # Phase 5). Default path (no TranscodingTempPath set). Throttling +
        # segment deletion keep it small; RAM is only used while transcoding.
        extraOptions = [ "--tmpfs=/config/cache/transcodes:rw,size=8g,mode=1777" ];
      };

      seerr = {
        image = images.seerr;
        networks = [ network ];
        ports = [ "5055:5055" ];
        extraOptions = [ "--init" ];
        environment = {
          TZ = tz;
          PORT = "5055";
          LOG_LEVEL = "info";
        };
        volumes = [
          "${root}/seerr:/app/config"
          "${assets}/img/banner-light.png:/app/public/logo_full.png:ro"
          "${assets}/img/banner-light.svg:/app/public/logo_full.svg:ro"
          "${assets}/img/icon-transparent.svg:/app/public/logo_stacked.svg:ro"
        ];
      };

      unpackerr = {
        image = images.unpackerr;
        networks = [ network ];
        user = "1000:1000";
        environment = {
          TZ = tz;
          UN_INTERVAL = "2m";
          UN_START_DELAY = "1m";
          UN_RETRY_DELAY = "5m";
          UN_MAX_RETRIES = "3";
          UN_PARALLEL = "1";
          UN_FILE_MODE = "0644";
          UN_DIR_MODE = "0755";
          UN_SONARR_0_URL = "http://sonarr:8989/sonarr";
          UN_SONARR_0_PATHS_0 = "/data/completed"; # qbittorrent's paths
          UN_SONARR_0_PROTOCOLS = "torrent";
          UN_SONARR_0_TIMEOUT = "10s";
          UN_SONARR_0_DELETE_ORIG = "false";
          UN_SONARR_0_DELETE_DELAY = "5m";
          UN_RADARR_0_URL = "http://radarr:7878/radarr";
          UN_RADARR_0_PATHS_0 = "/data/completed";
          UN_RADARR_0_PROTOCOLS = "torrent";
          UN_RADARR_0_TIMEOUT = "10s";
          UN_RADARR_0_DELETE_ORIG = "false";
          UN_RADARR_0_DELETE_DELAY = "5m";
        };
        environmentFiles = [ config.sops.templates."unpackerr.env".path ];
        volumes = [
          "${media}/downloads/completed:/data/completed"
          "${media}/downloads/incomplete:/data/incomplete"
        ];
      };
    };

    # Every container waits for the shared network and the NFS media mount.
    systemd.services =
      lib.mapAttrs' (
        name: _:
        lib.nameValuePair "podman-${name}" {
          after = [ "podman-network-arrflix.service" ];
          requires = [ "podman-network-arrflix.service" ];
          unitConfig.RequiresMountsFor = [ media ];
        }
      ) config.virtualisation.oci-containers.containers
      // {
        # The shared network (compose created it; oci-containers does not).
        podman-network-arrflix = {
          description = "podman network ${network}";
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${lib.getExe pkgs.podman} network create --ignore ${network}";
          };
        };
      };
  }

  (envFile "gluetun" ''
    OPENVPN_USER=${ph.openvpn_user}+pmp
    OPENVPN_PASSWORD=${ph.openvpn_password}
  '')
  (envFile "prowlarr" "PROWLARR__AUTH__APIKEY=${ph.prowlarr_key}\n")
  (envFile "sonarr" "SONARR__AUTH__APIKEY=${ph.sonarr_key}\n")
  (envFile "radarr" "RADARR__AUTH__APIKEY=${ph.radarr_key}\n")
  (envFile "bazarr" "BAZARR__AUTH__APIKEY=${ph.bazarr_key}\n")
  {
    # qbittorrent restarts on its own (image bump, health check) don't make
    # gluetun re-run its port-forward up command, so push the current
    # forwarded port once the web UI answers.
    systemd.services.podman-qbittorrent.postStart = ''
      podman=${lib.getExe pkgs.podman}
      port=$($podman exec gluetun cat /tmp/gluetun/forwarded_port) || exit 0
      for _ in $(seq 30); do
        $podman exec gluetun wget -qO- \
          --post-data "json={\"listen_port\":$port}" \
          http://127.0.0.1:5656/api/v2/app/setPreferences && exit 0
        sleep 2
      done
      echo "could not set qbittorrent listen port to $port" >&2
    '';
  }

  (envFile "unpackerr" ''
    UN_SONARR_0_API_KEY=${ph.sonarr_key}
    UN_RADARR_0_API_KEY=${ph.radarr_key}
  '')
]
