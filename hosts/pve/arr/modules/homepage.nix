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
  glancesPort = 61208; # Glances REST API for the Stats charts, localhost only

  tailnet = "arr.fable-company.ts.net";
  truenas = "192.168.0.250";
  prometheus = "http://monitoring.fable-company.ts.net:9090";
  grafana = "http://monitoring.fable-company.ts.net:3000";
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
    cardStyle = "hairline"; # thin borders instead of shadows
    blockStyle = "refined"; # heavier stat values
    font = "plexData"; # monospaced numbers, Manrope for text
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
        # Two nested groups side by side: calendar | Jellyfin + Seerr
        Now = {
          header = false;
          style = "row";
          columns = 2;
          Upcoming = {
            icon = "mdi-calendar-clock";
            style = "row";
            columns = 1;
          };
          Watch = {
            icon = "mdi-play-circle";
            style = "row";
            columns = 1;
          };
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
        # the other pve VMs: mine, git, vault
        Apps = {
          icon = "mdi-apps";
          style = "row";
          columns = 5;
        };
      }
      {
        Infrastructure = {
          icon = "mdi-server-network";
          style = "row";
          columns = 4;
        };
      }
      {
        # live charts from Glances (services.glances below)
        Stats = {
          icon = "mdi-chart-areaspline";
          style = "row";
          columns = 4;
        };
      }
      # labelled bookmark lists; the three groups flex to share one row
      { Monitoring.icon = "mdi-chart-box-outline"; }
      { Tools.icon = "mdi-toolbox"; }
      { Dev.icon = "mdi-code-tags"; }
      { Personal.icon = "mdi-account"; }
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
          # "Mon, Dec 7, 14:05": short enough not to clip at the right edge
          weekday = "short";
          month = "short";
          day = "numeric";
          hour = "2-digit";
          minute = "2-digit";
          hour12 = false;
        };
      };
    }
  ];

  services = [
    {
      Now = [
        {
          Upcoming = [
            {
              # Integrations reference the Sonarr/Radarr entries in "Library".
              Releases.widget = {
                type = "calendar";
                view = "agenda";
                maxEvents = 8;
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
                  enableNowPlaying = true; # current streams (who, what, progress)
                  enableUser = true; # show who is watching
                  showEpisodeNumber = true;
                  expandOneStreamToTwoRows = true;
                };
              };
            }
            {
              Seerr = {
                icon = "seerr.png";
                href = "https://request.cinelist.net";
                description = "Request movies & shows";
                siteMonitor = local 5055;
                widget = {
                  type = "seerr";
                  url = local 5055;
                  key = "{{HOMEPAGE_VAR_SEERR_KEY}}";
                };
              };
            }
            {
              Jellystat = {
                icon = "jellystat.png";
                href = "https://${tailnet}:8443"; # own port, see jellystat.nix
                description = "Who watched what";
                siteMonitor = local 3001;
              };
            }
          ];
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
              enableQueue = false; # counts only; the queue list made the row tall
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
              fields = [
                "numberOfGrabs"
                "numberOfQueries"
              ];
            };
          };
        }
      ];
    }
    {
      Downloads = [
        {
          # stats only: the long torrent list came from enableLeechProgress (off)
          qBittorrent = {
            icon = "qbittorrent.png";
            href = url "qbit/";
            description = "Torrent client (via VPN)";
            siteMonitor = local 5656;
            widget = {
              type = "qbittorrent";
              url = local 5656;
              username = "admin";
              password = "{{HOMEPAGE_VAR_QBIT_PASSWORD}}";
              fields = [
                "download"
                "upload"
                "leech"
                "seed"
              ];
            };
          };
        }
        {
          qui = {
            icon = "qui.png";
            href = url "qui/";
            description = "Torrent manager";
            siteMonitor = "${local 7476}/qui/"; # qui only answers under its base URL
          };
        }
        {
          Gluetun = {
            icon = "gluetun.png";
            description = "ProtonVPN tunnel for qBittorrent";
            widget = {
              type = "gluetun";
              url = local 8000;
              fields = [
                "public_ip"
                "country"
                "port_forwarded"
              ];
            };
          };
        }
      ];
    }
    {
      # the other pve VMs (hosts/pve/{mine,git,vault})
      Apps = [
        {
          Minecraft = {
            icon = "minecraft.png";
            href = "${grafana}/d/minecraft";
            description = "Fabric 1.21 · mine.fable-company.ts.net";
            widget = {
              type = "minecraft"; # online, players, version (server list ping)
              url = "udp://mine.fable-company.ts.net:25565";
            };
          };
        }
        {
          BlueMap = {
            icon = "bluemap.png";
            href = "https://mine-map.adob.dev/";
            description = "Live map of the Minecraft world";
            siteMonitor = "https://mine-map.adob.dev/";
          };
        }
        {
          Forgejo = {
            icon = "forgejo.png";
            href = "https://git.fable-company.ts.net/";
            description = "Git + CI runner";
            siteMonitor = "https://git.fable-company.ts.net/";
          };
        }
        {
          Vaultwarden = {
            icon = "vaultwarden.png";
            href = "https://vault.fable-company.ts.net/";
            description = "Passwords";
            siteMonitor = "https://vault.fable-company.ts.net/";
          };
        }
        {
          Vault = {
            icon = "hashicorp-vault.png";
            href = "https://vault.fable-company.ts.net/vault/ui/";
            description = "Secrets (HashiCorp Vault)";
            siteMonitor = "https://vault.fable-company.ts.net/vault/ui/";
          };
        }
      ];
    }
    {
      # Cloudflare token: terraform (hosts/pve/arr/terraform/cloudflare.tf).
      # Proxmox token: homepage@pve (PVEAuditor on /), made once with pveum.
      Infrastructure = [
        {
          Proxmox = {
            icon = "proxmox.png";
            href = "https://pve.fable-company.ts.net:8006";
            description = "Hypervisor";
            widget = {
              type = "proxmox";
              url = "https://pve.fable-company.ts.net:8006";
              username = "{{HOMEPAGE_VAR_PVE_TOKEN_ID}}";
              password = "{{HOMEPAGE_VAR_PVE_TOKEN_SECRET}}";
              node = "pve";
            };
          };
        }
        {
          TrueNAS = {
            icon = "truenas.png";
            href = "https://${truenas}";
            description = "Media storage (NFS)";
            widget = {
              type = "truenas";
              version = 2; # TrueNAS >= 25.04 (websocket API)
              url = "https://${truenas}";
              key = "{{HOMEPAGE_VAR_TRUENAS_KEY}}";
              enablePools = true;
            };
          };
        }
        {
          Traefik = {
            icon = "traefik.png";
            href = url "traefik/dashboard/";
            description = "Reverse proxy";
            widget = {
              type = "traefik";
              # API lives under the dashboard's basePath
              url = url "traefik";
            };
          };
        }
        {
          # monitoring VM (hosts/pve/monitoring)
          Grafana = {
            icon = "grafana.png";
            href = grafana;
            description = "Dashboards · alerts go to Discord + Buzz";
            # live numbers from Prometheus (the same queries as Grafana's overview)
            widget = {
              type = "prometheusmetric";
              url = prometheus;
              refreshInterval = 60000;
              metrics = [
                {
                  label = "Alerts firing";
                  query = ''count(ALERTS{alertstate="firing"}) or vector(0)'';
                }
                {
                  label = "*arr issues";
                  query = ''count({__name__=~"(sonarr|radarr|prowlarr|bazarr)_system_health_issues"} > 0) or vector(0)'';
                }
                {
                  label = "Download queue";
                  query = ''sum({__name__=~"(sonarr|radarr)_queue_total"}) or vector(0)'';
                }
              ];
            };
          };
        }
        {
          Prometheus = {
            icon = "prometheus.png";
            href = prometheus;
            description = "Metrics store · scrape targets";
            widget = {
              type = "prometheus"; # targets up / down / total
              url = prometheus;
            };
          };
        }
        {
          "Cloudflare Tunnel" = {
            icon = "cloudflare.png";
            description = "gaspar / request → arr";
            widget = {
              type = "cloudflared";
              accountid = "{{HOMEPAGE_VAR_CF_ACCOUNT_ID}}";
              tunnelid = "{{HOMEPAGE_VAR_CF_TUNNEL_ID}}";
              key = "{{HOMEPAGE_VAR_CF_TOKEN}}";
              fields = [ "status" ]; # origin_ip is a full IPv6 that crowds the card
            };
          };
        }
      ];
    }
    {
      # Glances charts (chart is the default). ens18 carries everything:
      # qBittorrent's VPN tunnel and the NFS traffic to TrueNAS.
      Stats =
        map
          (
            { name, metric, ... }@m:
            {
              ${name}.widget = {
                type = "glances";
                url = local glancesPort;
                version = 4;
                inherit metric;
                pointsLimit = 30;
              }
              // removeAttrs m [
                "name"
                "metric"
              ];
            }
          )
          [
            {
              name = "CPU";
              metric = "cpu";
              chartMax = 100;
            }
            {
              name = "Memory";
              metric = "memory";
            }
            {
              name = "Network";
              metric = "network:ens18";
            }
            {
              name = "Disk I/O";
              metric = "disk:sda";
            }
          ];
    }
  ];

  # Labelled bookmarks. Simple Icons are one-color masks (grey by default);
  # the `si-name-#hex` suffix tints them in their brand color.
  bm = name: icon: href: description: {
    ${name} = [ { inherit icon href description; } ];
  };
  bookmarks = [
    {
      # Grafana dashboards built in hosts/pve/monitoring/dashboards
      Monitoring = [
        (bm "Overview" "grafana.png" "${grafana}/d/homelab-overview" "All hosts at a glance")
        (bm "Media stack" "jellyfin.png" "${grafana}/d/media" "Jellyfin, VPN, downloads")
        (bm "Minecraft" "minecraft.png" "${grafana}/d/minecraft" "TPS, players, JVM")
        (bm "Alerts" "prometheus.png" "${prometheus}/alerts" "What is firing")
      ];
    }
    {
      Tools = [
        (bm "Cloudflare" "si-cloudflare-#F38020" "https://dash.cloudflare.com/" "DNS, tunnels")
        (bm "Backstage" "si-backstage-#9BF0E1" "https://backstage.developing.company/" "Service catalog")
        (bm "Rybbit" "rybbit.png" "https://a.developing.company/" "Web analytics")
        (bm "LLM Gateway" "mdi-robot-outline-#22D3EE" "https://llm.developing.company/" "Model proxy")
        (bm "Claude" "si-claude-#D97757" "https://claude.ai/new" "New chat")
      ];
    }
    {
      Dev = [
        (bm "GitHub" "si-github-#F0F6FC" "https://github.com/" "Home")
        (bm "andre-brandao" "https://github.com/andre-brandao.png" "https://github.com/andre-brandao"
          "My repos"
        )
        (bm "Railway" "si-railway-#B794F4" "https://railway.com/dashboard" "Deploys")
        (bm "Svelte" "si-svelte-#FF3E00" "https://svelte.dev/docs" "Svelte & SvelteKit docs")
        (bm "DaisyUI" "si-daisyui-#1AD1A5" "https://daisyui.com/components/" "Components")
        (bm "Drizzle" "si-drizzle-#C5F74F" "https://orm.drizzle.team/docs/overview" "ORM docs")
      ];
    }
    {
      Personal = [
        (bm "Proton Mail" "si-protonmail-#8B6CFF" "https://mail.proton.me/u/1/inbox" "Inbox")
        (bm "YouTube" "si-youtube-#FF0000" "https://youtube.com/" "Videos")
        (bm "Reddit" "si-reddit-#FF4500" "https://reddit.com/" "Front page")
      ];
    }
  ];

  # Near-black with one soft brand-red glow at the top; card borders come from
  # cardStyle = "hairline". Red group icons and hover accent.
  customCSS = ''
    html, body {
      background-color: #09090b !important;
      background-image: radial-gradient(80rem 40rem at 50% -12rem, ${brand}2e, transparent 70%) !important;
      background-attachment: fixed !important;
    }
    .service-card, .widget-container {
      background-color: rgb(24 24 27 / 0.85) !important;
    }
    .service-card:hover { border-color: ${brand}80 !important; }
    .service-group-icon { color: ${brand}; }
    .service-group-name { letter-spacing: 0.02em; }
    /* logo widget renders its icon in a 48x48 box; give the wide banner room */
    .information-widget-logo .resolved img {
      height: 3.5rem !important; width: auto !important; max-width: none !important;
    }
    .information-widget-logo { background-color: transparent !important; box-shadow: none !important; }
    /* bookmarks: same brand-red hover as the service cards, slight lift */
    .bookmark a { border: 1px solid transparent; }
    .bookmark a:hover { border-color: ${brand}80 !important; transform: translateY(-1px); }
    .bookmark-group-icon { color: ${brand}; }
    .bookmark-description { opacity: 0.7; }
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
    seerr_key = { };
    qbit_password = { };
    truenas_key = { };
    # written by terraform (secrets.tf)
    cf_homepage_token = { };
    cf_account_id = { };
    cf_tunnel_id = { };
    pve_homepage_token_id = { };
    pve_homepage_token_secret = { };
  };
  sops.templates."homepage.env" = {
    restartUnits = [ "podman-homepage.service" ];
    content = ''
      HOMEPAGE_VAR_PROWLARR_KEY=${ph.prowlarr_key}
      HOMEPAGE_VAR_SONARR_KEY=${ph.sonarr_key}
      HOMEPAGE_VAR_RADARR_KEY=${ph.radarr_key}
      HOMEPAGE_VAR_BAZARR_KEY=${ph.bazarr_key}
      HOMEPAGE_VAR_JELLYFIN_KEY=${ph.jellyfin_key}
      HOMEPAGE_VAR_SEERR_KEY=${ph.seerr_key}
      HOMEPAGE_VAR_QBIT_PASSWORD=${ph.qbit_password}
      HOMEPAGE_VAR_TRUENAS_KEY=${ph.truenas_key}
      HOMEPAGE_VAR_CF_TOKEN=${ph.cf_homepage_token}
      HOMEPAGE_VAR_CF_ACCOUNT_ID=${ph.cf_account_id}
      HOMEPAGE_VAR_CF_TUNNEL_ID=${ph.cf_tunnel_id}
      HOMEPAGE_VAR_PVE_TOKEN_ID=${ph.pve_homepage_token_id}
      HOMEPAGE_VAR_PVE_TOKEN_SECRET=${ph.pve_homepage_token_secret}
    '';
  };

  # Data source for the Stats charts. API only (no web UI), bound to
  # localhost: homepage runs on the host network and reaches it there.
  services.glances = {
    enable = true;
    port = glancesPort;
    extraArgs = [
      "--webserver"
      "--disable-webui"
      "--bind"
      "127.0.0.1"
    ];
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
