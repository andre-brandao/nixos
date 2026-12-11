# Alerts: Prometheus rules -> Alertmanager -> Discord + Buzz (webhooks in sops:
# discord_webhook, buzz_webhook). Alertmanager is local only (127.0.0.1:9093); Grafana's
# overview shows the firing count (ALERTS).
#
# Add a rule: one entry in `rules` below. `for` is how long it must stay true
# before a message goes out, so short blips (a restart, a rescan) stay quiet.
{ config, ... }:
let
  rule = alert: expr: for: summary: {
    inherit alert expr for;
    labels.severity = "warning";
    annotations.summary = summary;
  };

  # "radarr" from job "exportarr-radarr" (Prometheus template)
  app = ''{{ reReplaceAll "exportarr-" "" $labels.job }}'';

  rules = [
    # ---- anything ----
    (rule "TargetDown" "up == 0" "5m" "{{ $labels.job }} on {{ $labels.instance }} is not answering")
    (rule "SystemdUnitFailed" ''node_systemd_unit_state{state="failed"} == 1'' "5m"
      "{{ $labels.instance }}: {{ $labels.name }} failed")
    (rule "DiskAlmostFull"
      ''node_filesystem_avail_bytes{fstype!~"tmpfs|ramfs|overlay|squashfs"} / node_filesystem_size_bytes < 0.10''
      "15m" "{{ $labels.instance }}: {{ $labels.mountpoint }} has under 10% free")

    # ---- media stack (arr) ----
    # Sonarr/Radarr/Prowlarr/Bazarr's own System > Status warnings
    # (indexer down, download client unreachable, root folder missing, ...)
    (rule "ArrHealthIssue" ''{__name__=~"(sonarr|radarr|prowlarr|bazarr)_system_health_issues"} > 0''
      "30m" "${app}: {{ $labels.message }}{{ $labels.issue }}") # bazarr labels it `issue`
    (rule "ArrAppDown" ''{__name__=~"(sonarr|radarr|prowlarr|bazarr)_system_status"} == 0'' "5m"
      "${app}: the app is not responding to its exporter")
    (rule "VpnPortNotForwarded" "gluetun_forwarded_port == 0" "15m"
      "gluetun has no forwarded port: qBittorrent can't accept incoming peers")
    (rule "QbittorrentStalled"
      ''sum(qbittorrent_torrent_states{name=~"downloading|stalledDL|metaDL"}) > 0 and sum(qbittorrent_global_download_speed_bytes) == 0''
      "2h" "qBittorrent has downloads queued but nothing has moved for 2h")

    # ---- minecraft (mine) ----
    # 20 TPS is full speed; under 15 for a while is lag players feel.
    # Server down is covered by TargetDown (the exporter runs inside it).
    (rule "MinecraftLowTps" "minecraft_tps < 15" "10m"
      "Minecraft on {{ $labels.instance }} is lagging: {{ $value | printf \"%.1f\" }} TPS")
  ];
in
{
  sops.secrets.discord_webhook = { };
  # Buzz workflow webhook (trigger: webhook -> send_message in #alerts); the
  # URL carries its ?secret=. Used by the relay in buzz-alerts.nix, which
  # formats the message; Alertmanager itself only talks to that relay.
  sops.secrets.buzz_webhook = { };
  sops.templates."alertmanager.env" = {
    restartUnits = [ "alertmanager.service" ];
    content = ''
      DISCORD_WEBHOOK=${config.sops.placeholder.discord_webhook}
      BUZZ_WEBHOOK=${config.sops.placeholder.buzz_webhook}
    '';
  };

  services.prometheus = {
    rules = [ (builtins.toJSON { groups = [ { name = "homelab"; inherit rules; } ]; }) ];

    alertmanagers = [ { static_configs = [ { targets = [ "127.0.0.1:9093" ]; } ]; } ];

    alertmanager = {
      enable = true;
      listenAddress = "127.0.0.1";
      port = 9093;
      environmentFile = config.sops.templates."alertmanager.env".path;
      # the webhooks are only filled in at start (envsubst), so the build-time
      # check would see "$DISCORD_WEBHOOK" and reject it as a URL
      checkConfig = false;
      configuration = {
        route = {
          receiver = "notify"; # Discord + Buzz, every alert to both
          group_by = [
            "alertname"
            "instance"
          ];
          group_wait = "1m";
          group_interval = "10m";
          repeat_interval = "12h";
          # Alerts that stay visible in Grafana (overview count, Media stack's
          # health table) but send nothing.
          routes = [
            {
              # one flaky public tracker failing and coming back; "All indexers
              # are unavailable" (no searches at all) does not match and still notifies
              matchers = [
                ''alertname="ArrHealthIssue"''
                ''message=~"Indexers unavailable due to failures.*"''
              ];
              receiver = "dashboard-only";
            }
          ];
        };
        receivers = [
          { name = "dashboard-only"; }
          {
            name = "notify";
            discord_configs = [
              {
                webhook_url = "$DISCORD_WEBHOOK";
                send_resolved = true;
              }
            ];
            webhook_configs = [
              {
                url = "http://127.0.0.1:9095/"; # buzz-alerts.nix relay
                send_resolved = true;
              }
            ];
          }
        ];
      };
    };
  };
}
