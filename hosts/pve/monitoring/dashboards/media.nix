# Media stack on `arr`: Jellyfin, the VPN, qBittorrent and the *arr apps.
# Sources: Jellyfin's built-in /metrics, json_exporter on gluetun's API,
# qbittorrent-exporter, exportarr (all in hosts/pve/arr/modules). Per-app
# detail: the "Media (*arr)" and "qBittorrent" dashboards.
{ d, ... }:
let
  jf = ''job="jellyfin"'';
  queue = ''{__name__=~"(sonarr|radarr)_queue_total"}'';
in
d.dashboard {
  uid = "media";
  title = "Media stack";
  panels = [
    (d.row "At a glance" 0)
    (d.set d.onlineStatus (d.stat "Jellyfin" (d.pos 0 1 4 4) "up{${jf}}" d.red0green1))
    # both gluetun probes answering = tunnel up and its API reachable
    (d.set d.onlineStatus (d.stat "VPN" (d.pos 4 1 4 4) ''min(up{job=~"gluetun-.*"})'' d.red0green1))
    (d.labelStat "VPN exit" (d.pos 8 1 4 4) "gluetun_vpn_info" "{{city}}, {{country}}")
    (d.set { fieldConfig.defaults.unit = "none"; } # 46297, not "46.3 K"
      (d.stat "Forwarded port" (d.pos 12 1 4 4) "max(gluetun_forwarded_port) or vector(0)" d.red0green1))
    (d.withLink "Show issues" (d.explore d.arrHealthIssues)
      (d.stat "*arr health issues" (d.pos 16 1 4 4) "count(${d.arrHealthIssues}) or vector(0)" d.green0red1))
    (d.stat "Download queue" (d.pos 20 1 4 4) "sum(${queue}) or vector(0)" d.neutral)

    (d.row "Jellyfin" 5)
    (d.graph "Requests by status" (d.pos 0 6 8 8) "reqps" [
      (d.q "sum by (code) (rate(http_requests_received_total{${jf}}[5m]))" "{{code}}")
    ])
    (d.graph "Response time (95th percentile)" (d.pos 8 6 8 8) "s" [
      (d.q "histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket{${jf}}[5m])))" "p95")
    ])
    (d.graph "Open connections" (d.pos 16 6 8 8) "none" [
      (d.q "microsoft_aspnetcore_server_kestrel_current_connections{${jf}}" "connections")
    ])
    (d.graph "Memory" (d.pos 0 14 12 8) "bytes" [
      (d.q "process_working_set_bytes{${jf}}" "working set")
      (d.q "dotnet_total_memory_bytes{${jf}}" ".NET heap")
    ])
    # transcoding is the big CPU user (no GPU on pve, PLAN.md Phase 4)
    (d.graph "CPU (cores busy)" (d.pos 12 14 12 8) "none" [
      (d.q "rate(process_cpu_seconds_total{${jf}}[5m])" "jellyfin")
    ])

    (d.row "Downloads" 22)
    (d.graph "qBittorrent speed" (d.pos 0 23 12 8) "Bps" [
      (d.q "qbittorrent_global_download_speed_bytes" "down")
      (d.q "qbittorrent_global_upload_speed_bytes" "up")
    ])
    (d.bars "Torrents by state" (d.pos 12 23 12 8) "none" [
      (d.q "qbittorrent_torrent_states > 0" "{{name}}")
    ])
    (d.graph "Download queue by app" (d.pos 0 31 12 8) "none" [
      (d.q queue "{{job}}")
    ])
    # changes when gluetun reconnects; 0 = no port, incoming peers blocked
    (d.set { fieldConfig.defaults.unit = "none"; } (d.graph "VPN forwarded port" (d.pos 12 31 12 8) "none" [
      (d.q "max(gluetun_forwarded_port)" "port")
    ]))

    (d.row "Library" 39)
    (d.graph "Missing (monitored, not downloaded)" (d.pos 0 40 8 8) "none" [
      (d.q "sum(sonarr_episode_missing_total)" "episodes")
      (d.q "sum(radarr_movie_missing_total)" "movies")
    ])
    (d.graph "Library size" (d.pos 8 40 8 8) "bytes" [
      (d.q "sum(sonarr_series_filesize_bytes)" "series")
      (d.q "sum(radarr_movie_filesize_total)" "movies")
    ])
    # every root folder is on the same NFS share (TrueNAS), so one number
    (d.graph "Free space on the media share" (d.pos 16 40 8 8) "bytes" [
      (d.q "max(radarr_rootfolder_freespace_bytes)" "free")
    ])
    # bazarr puts its text in `issue`, the others in `message`
    (d.table "Health issues (System > Status in each app)" (d.pos 0 48 24 6) d.arrHealthIssues [
      "job"
      "message"
      "issue"
    ])
  ];
}
