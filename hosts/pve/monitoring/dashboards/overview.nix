# Grafana home page: one-screen homelab overview. Details live in the other
# dashboards (top-bar "Dashboards" dropdown): Media stack, Minecraft, Node
# Exporter Full, Proxmox, Traefik, Cloudflare Tunnels, Media (*arr), qBittorrent.
{ d, ... }:
let
  node = ''job="node"'';
  cpu = ''100 * (1 - avg by (instance) (rate(node_cpu_seconds_total{${node},mode="idle"}[5m])))'';
in
d.dashboard {
  uid = "homelab-overview";
  title = "Homelab overview";
  panels = [
    (d.stat "Targets down" (d.pos 0 0 6 4) "count(up == 0) or vector(0)" d.green0red1)
    (d.stat "Targets up" (d.pos 6 0 6 4) "count(up == 1)" d.red0green1)
    (d.stat "Proxmox guests running" (d.pos 12 0 6 4) ''sum(pve_up{id=~"qemu/.*|lxc/.*"})'' d.red0green1)
    (d.stat "Cloudflare tunnel connections" (d.pos 18 0 6 4) "sum(cloudflared_tunnel_ha_connections) or vector(0)" d.red0green1)

    (d.percentBars "CPU" (d.pos 0 4 8 8) [ (d.q cpu "{{instance}}") ])
    (d.percentBars "Memory" (d.pos 8 4 8 8) [
      (d.q "100 * (1 - node_memory_MemAvailable_bytes{${node}} / node_memory_MemTotal_bytes{${node}})" "{{instance}}")
    ])
    (d.percentBars "Root disk" (d.pos 16 4 8 8) [
      (d.q ''100 * (1 - node_filesystem_avail_bytes{${node},mountpoint="/"} / node_filesystem_size_bytes{${node},mountpoint="/"})'' "{{instance}}")
    ])

    # share of time something waits on disk (the pve SSD pool, PLAN.md Phase 5)
    (d.graph "Disk wait (I/O pressure)" (d.pos 0 12 12 8) "percent" [
      (d.q "100 * rate(node_pressure_io_waiting_seconds_total{${node}}[5m])" "{{instance}}")
    ])
    (d.graph "CPU" (d.pos 12 12 12 8) "percent" [ (d.q cpu "{{instance}}") ])

    (d.percentBars "Proxmox storage" (d.pos 0 20 8 8) [
      (d.q ''100 * pve_disk_usage_bytes{id=~"storage/.*"} / pve_disk_size_bytes{id=~"storage/.*"}'' "{{id}}")
    ])
    (d.graph "Traefik requests" (d.pos 8 20 16 8) "reqps" [
      (d.q "sum by (service) (rate(traefik_service_requests_total[5m]))" "{{service}}")
    ])

    # ---- services: details in the Media stack and Minecraft dashboards ----
    (d.withLink "Show alerts" "http://monitoring.fable-company.ts.net:9090/alerts"
      (d.stat "Firing alerts" (d.pos 0 28 6 4) ''count(ALERTS{alertstate="firing"}) or vector(0)'' d.green0red1))
    (d.withLink "Show issues" (d.explore d.arrHealthIssues)
      (d.stat "*arr health issues" (d.pos 6 28 6 4) "count(${d.arrHealthIssues}) or vector(0)" d.green0red1))
    (d.withLink "Media stack" "/d/media"
      (d.stat "Download queue" (d.pos 12 28 6 4) ''sum({__name__=~"(sonarr|radarr)_queue_total"}) or vector(0)'' d.neutral))
    (d.withLink "Minecraft" "/d/minecraft"
      (d.stat "Minecraft players" (d.pos 18 28 6 4) "sum(minecraft_players_online) or vector(0)" d.neutral))

    (d.graph "qBittorrent speed" (d.pos 0 32 12 8) "Bps" [
      (d.q "qbittorrent_global_download_speed_bytes" "down")
      (d.q "qbittorrent_global_upload_speed_bytes" "up")
    ])
    (d.graph "Minecraft tick rate" (d.pos 12 32 12 8) "none" [ (d.q "minecraft_tps" "TPS") ])
  ];
}
