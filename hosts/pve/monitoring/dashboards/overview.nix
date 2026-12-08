# Grafana home page: one screen across the homelab. Details live in the other
# dashboards (top-bar "Dashboards" dropdown): Hosts, Media stack, Minecraft,
# Proxmox, Node Exporter Full, Traefik, Cloudflare Tunnels, ...
#
#   tiles          alerts, guests, tunnel, *arr issues, players
#   Proxmox        every guest (the Proxmox dashboard's allocation table) +
#                  the pve host's CPU and memory
#   VMs            node exporter on each NixOS VM (detail: Hosts dashboard)
#   services       traffic, downloads, minecraft
{ d, ... }:
let
  node = ''job="node"'';
  cpu = ''100 * (1 - avg by (instance) (rate(node_cpu_seconds_total{${node},mode="idle"}[5m])))'';

  # Proxmox: guests (VMs, containers) and the host node itself
  guest = "pve_guest_info";
  host = "pve_node_info";
  running = "pve_up == 1";
in
d.dashboard {
  uid = "homelab-overview";
  title = "Homelab overview";
  panels = [
    # ---- tiles ----
    (d.withLink "Show alerts" "http://monitoring.fable-company.ts.net:9090/alerts"
      (d.stat "Firing alerts" (d.pos 0 0 4 4) ''count(ALERTS{alertstate="firing"}) or vector(0)'' d.green0red1))
    (d.stat "Targets down" (d.pos 4 0 4 4) "count(up == 0) or vector(0)" d.green0red1)
    (d.stat "Guests running" (d.pos 8 0 4 4) "sum(pve_up and on (id) ${guest})" d.red0green1)
    (d.stat "Tunnel connections" (d.pos 12 0 4 4) "sum(cloudflared_tunnel_ha_connections) or vector(0)" d.red0green1)
    (d.withLink "Show issues" (d.explore d.arrHealthIssues)
      (d.stat "*arr health issues" (d.pos 16 0 4 4) "count(${d.arrHealthIssues}) or vector(0)" d.green0red1))
    (d.withLink "Minecraft" "/d/minecraft"
      (d.stat "Minecraft players" (d.pos 20 0 4 4) "sum(minecraft_players_online) or vector(0)" d.neutral))

    # ---- Proxmox ----
    (d.set { options.sortBy = [ { displayName = "ID"; desc = false; } ]; } (d.summaryTable {
      title = "Proxmox guests";
      gridPos = d.pos 0 4 14 14;
      key = "id";
      labels = "sum by (id, name, type) (${guest})";
      rename = {
        id = "ID";
        name = "Name";
        type = "Type";
      };
      columns = [
        (d.column "Status" "sum by (id) (pve_up and on (id) ${guest})" // { mappings = d.runningMappings; })
        (d.column "vCPUs" "sum by (id) (pve_cpu_usage_limit and on (id) ${guest})")
        (d.column "CPU" "sum by (id) (pve_cpu_usage_ratio and on (id) ${guest} and on (id) ${running})"
          // { unit = "percentunit"; steps = d.loadSteps; })
        (d.column "Memory" "sum by (id) (pve_memory_size_bytes and on (id) ${guest})" // { unit = "bytes"; })
        # stopped guests and templates have no usage: the cell stays empty
        (d.column "Memory used" ''sum by (id) (pve_memory_usage_bytes / pve_memory_size_bytes and on (id) ${guest}{template!="1"} and on (id) ${running})''
          // { unit = "percentunit"; steps = d.loadSteps; })
        (d.column "Disk" "sum by (id) (pve_disk_size_bytes and on (id) ${guest})" // { unit = "bytes"; })
      ];
    }))
    (d.set { fieldConfig.defaults = { min = 0; max = 1; }; } (d.graph "pve CPU" (d.pos 14 4 6 7) "percentunit" [
      (d.q "pve_cpu_usage_ratio and on (id) ${host}" "used")
    ]))
    (d.graph "pve memory" (d.pos 14 11 6 7) "bytes" [
      (d.q "pve_memory_usage_bytes and on (id) ${host}" "used")
      (d.q "pve_memory_size_bytes and on (id) ${host}" "total")
    ])
    (d.gauge "pve CPU now" (d.pos 20 4 4 7) "pve_cpu_usage_ratio and on (id) ${host}")
    (d.gauge "pve memory now" (d.pos 20 11 4 7) "pve_memory_usage_bytes / pve_memory_size_bytes and on (id) ${host}")

    # ---- NixOS VMs (node exporter) ----
    (d.withLink "Hosts dashboard" "/d/hosts" (d.percentBars "VM CPU" (d.pos 0 18 8 8) [ (d.q cpu "{{instance}}") ]))
    (d.withLink "Hosts dashboard" "/d/hosts" (d.percentBars "VM memory" (d.pos 8 18 8 8) [
      (d.q "100 * (1 - node_memory_MemAvailable_bytes{${node}} / node_memory_MemTotal_bytes{${node}})" "{{instance}}")
    ]))
    (d.withLink "Hosts dashboard" "/d/hosts" (d.percentBars "VM root disk" (d.pos 16 18 8 8) [
      (d.q ''100 * (1 - node_filesystem_avail_bytes{${node},mountpoint="/"} / node_filesystem_size_bytes{${node},mountpoint="/"})'' "{{instance}}")
    ]))
    # share of time something waits on disk (the pve SSD pool, PLAN.md Phase 5)
    (d.graph "Disk wait (I/O pressure)" (d.pos 0 26 12 8) "percent" [
      (d.q "100 * rate(node_pressure_io_waiting_seconds_total{${node}}[5m])" "{{instance}}")
    ])
    (d.percentBars "Proxmox storage" (d.pos 12 26 12 8) [
      (d.q ''100 * pve_disk_usage_bytes{id=~"storage/.*"} / pve_disk_size_bytes{id=~"storage/.*"}'' "{{id}}")
    ])

    # ---- services ----
    (d.graph "Traefik requests" (d.pos 0 34 8 8) "reqps" [
      (d.q "sum by (service) (rate(traefik_service_requests_total[5m]))" "{{service}}")
    ])
    (d.withLink "Media stack" "/d/media" (d.graph "qBittorrent speed" (d.pos 8 34 8 8) "Bps" [
      (d.q "qbittorrent_global_download_speed_bytes" "down")
      (d.q "qbittorrent_global_upload_speed_bytes" "up")
    ]))
    (d.withLink "Minecraft" "/d/minecraft" (d.graph "Minecraft tick rate" (d.pos 16 34 8 8) "none" [
      (d.q "minecraft_tps" "TPS")
    ]))
  ];
}
