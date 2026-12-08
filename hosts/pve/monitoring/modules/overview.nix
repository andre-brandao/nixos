# Grafana home page: one-screen homelab overview, built here in Nix.
# Details live in the provisioned dashboards (grafana.nix): Node Exporter
# Full, Proxmox, Traefik, Cloudflare Tunnels, Media (*arr), qBittorrent.
{ pkgs, ... }:
let
  ds = {
    type = "prometheus";
    uid = "prometheus";
  };
  target = expr: legend: {
    datasource = ds;
    inherit expr;
    legendFormat = legend;
    refId = "A";
  };
  pos = x: y: w: h: { inherit x y w h; };

  stat = title: gridPos: expr: thresholds: {
    type = "stat";
    inherit title gridPos;
    datasource = ds;
    targets = [ (target expr "") ];
    options = {
      colorMode = "background";
      graphMode = "none";
      reduceOptions.calcs = [ "lastNotNull" ];
    };
    fieldConfig.defaults.thresholds = {
      mode = "absolute";
      steps = thresholds;
    };
  };
  green0red1 = [
    { color = "green"; value = null; }
    { color = "red"; value = 1; }
  ];
  red0green1 = [
    { color = "red"; value = null; }
    { color = "green"; value = 1; }
  ];

  # one bar per instance, green < 70% < orange < 85% < red
  bars = title: gridPos: expr: legend: {
    type = "bargauge";
    inherit title gridPos;
    datasource = ds;
    targets = [ (target expr legend) ];
    options = {
      displayMode = "gradient";
      orientation = "horizontal";
      reduceOptions.calcs = [ "lastNotNull" ];
    };
    fieldConfig.defaults = {
      unit = "percent";
      min = 0;
      max = 100;
      thresholds = {
        mode = "absolute";
        steps = [
          { color = "green"; value = null; }
          { color = "orange"; value = 70; }
          { color = "red"; value = 85; }
        ];
      };
    };
  };

  graph = title: gridPos: expr: legend: unit: {
    type = "timeseries";
    inherit title gridPos;
    datasource = ds;
    targets = [ (target expr legend) ];
    fieldConfig.defaults = {
      inherit unit;
      custom.fillOpacity = 10;
    };
    options.legend = {
      displayMode = "list";
      placement = "bottom";
    };
  };

  node = ''job="node"'';

  overview = {
    uid = "homelab-overview";
    title = "Homelab overview";
    tags = [ "homelab" ];
    timezone = "browser";
    refresh = "1m";
    time = {
      from = "now-6h";
      to = "now";
    };
    schemaVersion = 39;
    links = [
      {
        title = "Dashboards";
        type = "dashboards";
        asDropdown = true;
        tags = [ ];
      }
    ];
    panels = [
      (stat "Targets down" (pos 0 0 6 4) "count(up == 0) or vector(0)" green0red1)
      (stat "Targets up" (pos 6 0 6 4) "count(up == 1)" red0green1)
      (stat "Proxmox guests running" (pos 12 0 6 4) ''sum(pve_up{id=~"qemu/.*|lxc/.*"})'' red0green1)
      (stat "Cloudflare tunnel connections" (pos 18 0 6 4) "sum(cloudflared_tunnel_ha_connections) or vector(0)" red0green1)

      (bars "CPU" (pos 0 4 8 8)
        ''100 * (1 - avg by (instance) (rate(node_cpu_seconds_total{${node},mode="idle"}[5m])))''
        "{{instance}}")
      (bars "Memory" (pos 8 4 8 8)
        "100 * (1 - node_memory_MemAvailable_bytes{${node}} / node_memory_MemTotal_bytes{${node}})"
        "{{instance}}")
      (bars "Root disk" (pos 16 4 8 8)
        ''100 * (1 - node_filesystem_avail_bytes{${node},mountpoint="/"} / node_filesystem_size_bytes{${node},mountpoint="/"})''
        "{{instance}}")

      # share of time something waits on disk (the pve SSD pool, PLAN.md Phase 5)
      (graph "Disk wait (I/O pressure)" (pos 0 12 12 8)
        "100 * rate(node_pressure_io_waiting_seconds_total{${node}}[5m])"
        "{{instance}}" "percent")
      (graph "CPU" (pos 12 12 12 8)
        ''100 * (1 - avg by (instance) (rate(node_cpu_seconds_total{${node},mode="idle"}[5m])))''
        "{{instance}}" "percent")

      (bars "Proxmox storage" (pos 0 20 8 8)
        ''100 * pve_disk_usage_bytes{id=~"storage/.*"} / pve_disk_size_bytes{id=~"storage/.*"}''
        "{{id}}")
      (graph "Traefik requests (arr)" (pos 8 20 16 8)
        "sum by (service) (rate(traefik_service_requests_total[5m]))"
        "{{service}}" "reqps")

      # ---- media stack (arr): exportarr, gluetun, qbittorrent, jellyfin ----
      (stat "Firing alerts" (pos 0 28 6 4) ''count(ALERTS{alertstate="firing"}) or vector(0)'' green0red1)
      (stat "*arr health issues" (pos 6 28 6 4)
        ''count({__name__=~"(sonarr|radarr|prowlarr|bazarr)_system_health_issues"} > 0) or vector(0)''
        green0red1)
      (stat "Download queue" (pos 12 28 6 4)
        ''sum({__name__=~"(sonarr|radarr)_queue_total"}) or vector(0)''
        [ { color = "blue"; value = null; } ])
      (stat "VPN forwarded port" (pos 18 28 6 4) "max(gluetun_forwarded_port) or vector(0)" red0green1)

      (graph "qBittorrent speed" (pos 0 32 12 8)
        ''label_replace(qbittorrent_global_download_speed_bytes, "dir", "down", "", "") or label_replace(qbittorrent_global_upload_speed_bytes, "dir", "up", "", "")''
        "{{dir}}" "Bps")
      (graph "Jellyfin memory" (pos 12 32 12 8)
        ''process_working_set_bytes{job="jellyfin"}''
        "jellyfin" "bytes")
    ];
  };
in
{
  # read by grafana.nix (provisioned with the other dashboards, set as home)
  _module.args.overviewDashboard = pkgs.writeText "homelab-overview.json" (builtins.toJSON overview);
}
