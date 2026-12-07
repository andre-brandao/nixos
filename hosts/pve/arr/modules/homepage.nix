# Native homepage at https://arr.<tailnet>/ (replaces the container + docker labels).
{ config, ... }:
let
  tailnet = "arr.fable-company.ts.net";
  url = path: "https://${tailnet}/${path}";
  local = port: "http://127.0.0.1:${toString port}";
  ph = config.sops.placeholder;
in
{
  sops.secrets = {
    jellyfin_key = { };
    jellyseerr_key = { };
    qbit_password = { };
  };
  sops.templates."homepage.env" = {
    restartUnits = [ "homepage-dashboard.service" ];
    content = ''
      HOMEPAGE_VAR_PROWLARR_KEY=${ph.prowlarr_key}
      HOMEPAGE_VAR_SONARR_KEY=${ph.sonarr_key}
      HOMEPAGE_VAR_RADARR_KEY=${ph.radarr_key}
      HOMEPAGE_VAR_BAZARR_KEY=${ph.bazarr_key}
      HOMEPAGE_VAR_JELLYFIN_KEY=${ph.jellyfin_key}
      HOMEPAGE_VAR_SEERR_KEY=${ph.jellyseerr_key}
      HOMEPAGE_VAR_QBIT_PASSWORD=${ph.qbit_password}
    '';
  };

  services.homepage-dashboard = {
    enable = true;
    listenPort = 3000;
    allowedHosts = "${tailnet},localhost:3000,127.0.0.1:3000";
    environmentFiles = [ config.sops.templates."homepage.env".path ];

    settings = {
      title = "arr";
      showStats = true;
      layout = {
        Calendar = { };
        Movies = { };
        Media = { };
        Arr = {
          style = "row";
          columns = 3;
        };
      };
    };

    widgets = [
      {
        resources = {
          cpu = true;
          memory = true;
          uptime = true;
          disk = [
            "/"
            "/mnt/media"
          ];
        };
      }
      {
        search = {
          provider = [
            "duckduckgo"
            "google"
            "brave"
          ];
          target = "_blank";
        };
      }
      {
        datetime = {
          text_size = "xl";
          format = {
            dateStyle = "short";
            timeStyle = "short";
            hour12 = true;
          };
        };
      }
      {
        openmeteo = {
          label = "Belo Horizonte";
          latitude = -19.9199;
          longitude = -43.9423;
          timezone = "America/Sao_Paulo";
          units = "metric";
          cache = 5;
        };
      }
    ];

    services =
      let
        calendar = view: {
          type = "calendar";
          inherit view;
          maxEvents = 10;
          showTime = true;
          integrations =
            map
              (t: {
                type = t;
                service_group = "Media";
                service_name = if t == "sonarr" then "Sonarr" else "Radarr";
                color = "lime";
                params.unmonitored = true;
              })
              [
                "sonarr"
                "radarr"
              ];
        };
      in
      [
        {
          Calendar = [
            { Calendario.widget = calendar "monthly" // { firstDayInWeek = "sunday"; }; }
            { Agenda.widget = calendar "agenda" // { previousDays = 3; }; }
          ];
        }
        {
          Movies = [
            {
              Jellyfin = {
                icon = "jellyfin.png";
                href = "http://${tailnet}:8096";
                description = "Media server";
                widget = {
                  type = "jellyfin";
                  url = local 8096;
                  key = "{{HOMEPAGE_VAR_JELLYFIN_KEY}}";
                  enableBlocks = true;
                };
              };
            }
            {
              Seerr = {
                icon = "jellyseerr.png";
                href = "http://${tailnet}:5055";
                description = "Requests";
                widget = {
                  type = "jellyseerr";
                  url = local 5055;
                  key = "{{HOMEPAGE_VAR_SEERR_KEY}}";
                };
              };
            }
          ];
        }
        {
          Media = [
            {
              Sonarr = {
                icon = "sonarr.png";
                href = url "sonarr";
                description = "TV series";
                widget = {
                  type = "sonarr";
                  url = "${local 8989}/sonarr";
                  key = "{{HOMEPAGE_VAR_SONARR_KEY}}";
                };
              };
            }
            {
              Radarr = {
                icon = "radarr.png";
                href = url "radarr";
                description = "Movies";
                widget = {
                  type = "radarr";
                  url = "${local 7878}/radarr";
                  key = "{{HOMEPAGE_VAR_RADARR_KEY}}";
                  enableQueue = true;
                };
              };
            }
            {
              Bazarr = {
                icon = "bazarr.png";
                href = url "bazarr";
                description = "Subtitles";
                widget = {
                  type = "bazarr";
                  url = "${local 6767}/bazarr";
                  key = "{{HOMEPAGE_VAR_BAZARR_KEY}}";
                };
              };
            }
          ];
        }
        {
          Arr = [
            {
              Prowlarr = {
                icon = "prowlarr.png";
                href = url "prowlarr";
                description = "Indexers";
                widget = {
                  type = "prowlarr";
                  url = "${local 9696}/prowlarr";
                  key = "{{HOMEPAGE_VAR_PROWLARR_KEY}}";
                };
              };
            }
            {
              qBittorrent = {
                icon = "qbittorrent.png";
                href = url "qbit/";
                description = "Torrents (via VPN)";
                widget = {
                  type = "qbittorrent";
                  url = local 5656;
                  username = "admin";
                  password = "{{HOMEPAGE_VAR_QBIT_PASSWORD}}";
                  enableLeechProgress = true;
                };
              };
            }
            {
              qui = {
                icon = "qui.png";
                href = url "qui/";
                description = "Torrent UI";
              };
            }
            {
              Gluetun = {
                icon = "gluetun.png";
                description = "ProtonVPN tunnel";
                widget = {
                  type = "gluetun";
                  url = local 8000;
                };
              };
            }
          ];
        }
      ];

    bookmarks = [
      {
        Developer = [
          { Github = [ { abbr = "GH"; href = "https://github.com/"; } ]; }
          { Svelte = [ { href = "https://svelte.dev/"; } ]; }
          { SvelteKit = [ { href = "https://kit.svelte.dev/"; } ]; }
          { DaisyUI = [ { href = "https://daisyui.com/"; } ]; }
          { Drizzle = [ { href = "https://orm.drizzle.team/docs/overview/"; } ]; }
          { "AndreB GH" = [ { href = "https://github.com/andre-brandao"; } ]; }
          { Railway = [ { href = "https://railway.com/dashboard"; } ]; }
          { ProtonMail = [ { href = "https://mail.proton.me/u/1/inbox"; } ]; }
        ];
      }
      {
        Entertainment = [
          { YouTube = [ { abbr = "YT"; href = "https://youtube.com/"; } ]; }
          { Reddit = [ { abbr = "RE"; href = "https://reddit.com/"; } ]; }
        ];
      }
    ];
  };
}
