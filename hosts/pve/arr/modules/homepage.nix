# homepage (gethomepage.dev) at https://arr.<tailnet>/, run as the official
# container so it can track upstream (nixpkgs lags: 26.05 ships 1.12, which
# can't talk to Jellyfin 12). Config is still declared here and written to
# YAML; each file is mounted read-only into /app/config.
#
# Host network: widget URLs below are the apps' 127.0.0.1 ports, as before.
# Images: assets/img is served at /images (logo, favicon).
#
# Update: bump `image`, rebuild. Check https://github.com/gethomepage/homepage/releases
{
  config,
  lib,
  pkgs,
  ...
}:
let
  image = "ghcr.io/gethomepage/homepage:v2.9.1";
  port = 3000;

  tailnet = "arr.fable-company.ts.net";
  url = path: "https://${tailnet}/${path}";
  local = p: "http://127.0.0.1:${toString p}";
  ph = config.sops.placeholder;
  yaml = pkgs.formats.yaml { };

  # GASPAR FLIX brand red (from the logo)
  brand = "#e0242b";

  settings = {
    title = "Gaspar Flix";
    description = "Media stack";
    favicon = "/images/icon-transparent.png";
    theme = "dark";
    color = "neutral";
    headerStyle = "boxedWidgets";
    hideVersion = true;
    statusStyle = "dot";
    useEqualHeights = true;
    target = "_blank";
    quicklaunch = {
      searchDescriptions = true;
      provider = "duckduckgo";
    };
    # Groups sort by this order (a list, so Nix keeps it). Service and bookmark
    # groups share it.
    layout = [
      {
        Upcoming = {
          icon = "mdi-calendar-clock";
          style = "row";
          columns = 1;
        };
      }
      {
        Watch = {
          icon = "mdi-play-circle";
          style = "row";
          columns = 2;
        };
      }
      {
        Library = {
          icon = "mdi-filmstrip-box-multiple";
          style = "row";
          columns = 4;
        };
      }
      {
        Downloads = {
          icon = "mdi-download-network";
          style = "row";
          columns = 3;
        };
      }
      {
        Dev = {
          icon = "mdi-code-tags";
          style = "row";
          columns = 4;
        };
      }
      {
        Personal = {
          icon = "mdi-account";
          style = "row";
          columns = 3;
        };
      }
    ];
  };

  widgets = [
    { logo.icon = "/images/banner-light.png"; }
    {
      resources = {
        label = "System";
        cpu = true;
        memory = true;
        uptime = true;
        disk = "/";
      };
    }
    {
      resources = {
        label = "Media";
        disk = "/mnt/media";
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
      openmeteo = {
        label = "Belo Horizonte";
        latitude = -19.9199;
        longitude = -43.9423;
        timezone = "America/Sao_Paulo";
        units = "metric";
        cache = 5;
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
  ];

  services = [
    {
      Upcoming = [
        {
          # Integrations reference the Sonarr/Radarr entries in "Library".
          Releases.widget = {
            type = "calendar";
            view = "agenda";
            maxEvents = 10;
            previousDays = 3;
            showTime = true;
            integrations =
              map
                (t: {
                  type = t;
                  service_group = "Library";
                  service_name = if t == "sonarr" then "Sonarr" else "Radarr";
                  color = if t == "sonarr" then "sky" else "amber";
                  params.unmonitored = true;
                })
                [
                  "sonarr"
                  "radarr"
                ];
          };
        }
      ];
    }
    {
      Watch = [
        {
          Jellyfin = {
            icon = "/images/icon-transparent.png";
            href = "https://gaspar.cinelist.net";
            description = "Gaspar Flix: stream movies & shows";
            siteMonitor = local 8096;
            widget = {
              type = "jellyfin";
              version = 2; # Jellyfin >= 12 (no /emby API prefix)
              url = local 8096;
              key = "{{HOMEPAGE_VAR_JELLYFIN_KEY}}";
              enableBlocks = true;
              enableNowPlaying = true;
            };
          };
        }
        {
          Seerr = {
            icon = "jellyseerr.png";
            href = "https://request.cinelist.net";
            description = "Request movies & shows";
            siteMonitor = local 5055;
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
      Library = [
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
      ];
    }
    {
      Downloads = [
        {
          # link only: the qbittorrent widget's torrent list was too long
          qBittorrent = {
            icon = "qbittorrent.png";
            href = url "qbit/";
            description = "Torrent client (via VPN)";
            siteMonitor = local 5656;
          };
        }
        {
          qui = {
            icon = "qui.png";
            href = url "qui/";
            description = "Torrent manager";
            siteMonitor = local 7476;
          };
        }
        {
          Gluetun = {
            icon = "gluetun.png";
            description = "ProtonVPN tunnel for qBittorrent";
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
      Dev = [
        {
          GitHub = [
            {
              icon = "si-github";
              href = "https://github.com/";
            }
          ];
        }
        {
          "AndreB GH" = [
            {
              icon = "si-github";
              href = "https://github.com/andre-brandao";
            }
          ];
        }
        {
          Railway = [
            {
              icon = "si-railway";
              href = "https://railway.com/dashboard";
            }
          ];
        }
        {
          Svelte = [
            {
              icon = "si-svelte";
              href = "https://svelte.dev/";
            }
          ];
        }
        {
          SvelteKit = [
            {
              icon = "si-svelte";
              href = "https://kit.svelte.dev/";
            }
          ];
        }
        {
          DaisyUI = [
            {
              icon = "si-daisyui";
              href = "https://daisyui.com/";
            }
          ];
        }
        {
          Drizzle = [
            {
              icon = "si-drizzle";
              href = "https://orm.drizzle.team/docs/overview/";
            }
          ];
        }
      ];
    }
    {
      Personal = [
        {
          ProtonMail = [
            {
              icon = "si-protonmail";
              href = "https://mail.proton.me/u/1/inbox";
            }
          ];
        }
        {
          YouTube = [
            {
              icon = "si-youtube";
              href = "https://youtube.com/";
            }
          ];
        }
        {
          Reddit = [
            {
              icon = "si-reddit";
              href = "https://reddit.com/";
            }
          ];
        }
      ];
    }
  ];

  # Dark background with a soft brand-red glow; glassy cards.
  customCSS = ''
    html, body {
      background-color: #0b0b0f !important;
      background-image:
        radial-gradient(60rem 40rem at 0% 0%, ${brand}33, transparent 60%),
        radial-gradient(50rem 35rem at 100% 100%, ${brand}1f, transparent 60%),
        radial-gradient(40rem 30rem at 100% 0%, #3b82f61a, transparent 60%) !important;
      background-attachment: fixed !important;
    }
    .service-card, .information-widget-resources, .information-widget-search,
    .information-widget-openmeteo, .information-widget-datetime {
      background-color: rgb(255 255 255 / 0.04) !important;
      border: 1px solid rgb(255 255 255 / 0.06);
      backdrop-filter: blur(8px);
    }
    .service-card:hover { border-color: ${brand}66; }
    .service-group-name { letter-spacing: 0.02em; }
    /* logo widget renders its icon in a 48x48 box; give the wide banner room */
    .information-widget-logo .resolved img {
      height: 3.5rem !important; width: auto !important; max-width: none !important;
    }
  '';

  configDir = {
    "settings.yaml" = yaml.generate "settings.yaml" settings;
    "widgets.yaml" = yaml.generate "widgets.yaml" widgets;
    "services.yaml" = yaml.generate "services.yaml" services;
    "bookmarks.yaml" = yaml.generate "bookmarks.yaml" bookmarks;
    "docker.yaml" = yaml.generate "docker.yaml" { };
    "kubernetes.yaml" = yaml.generate "kubernetes.yaml" { };
    "proxmox.yaml" = yaml.generate "proxmox.yaml" { };
    "custom.css" = pkgs.writeText "custom.css" customCSS;
    "custom.js" = pkgs.writeText "custom.js" "";
  };
in
{
  sops.secrets = {
    jellyfin_key = { };
    jellyseerr_key = { };
    qbit_password = { };
  };
  sops.templates."homepage.env" = {
    restartUnits = [ "podman-homepage.service" ];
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

  virtualisation.oci-containers.containers.homepage = {
    inherit image;
    extraOptions = [ "--network=host" ];
    environment = {
      PORT = toString port;
      HOMEPAGE_ALLOWED_HOSTS = "${tailnet},localhost:${toString port},127.0.0.1:${toString port}";
      LOG_TARGETS = "stdout";
      TZ = config.time.timeZone;
    };
    environmentFiles = [ config.sops.templates."homepage.env".path ];
    volumes = lib.mapAttrsToList (name: file: "${file}:/app/config/${name}:ro") configDir ++ [
      "${../assets/img}:/app/public/images:ro"
      "/mnt/media:/mnt/media:ro" # for the Media disk widget
    ];
  };

}
