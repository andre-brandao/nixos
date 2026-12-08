# Container health checks, all in one table.
#
# Each command runs inside its container once a minute. After 3 failures in
# a row podman restarts the container, so a hung app doesn't sit "running".
# The 30s timeout is deliberate: the pve disk pool can stall for seconds under
# load, and a too-eager check would restart apps exactly when that hurts most.
#
# Not here:
#   gluetun    has its own check in arr.nix and is never auto-restarted by
#              podman: qbittorrent lives in its network namespace.
#   unpackerr  has no web endpoint.
{ lib, ... }:
let
  curl = url: "curl -fsS -o /dev/null ${url}";
  wget = url: "wget -q --spider ${url}"; # images that ship busybox, not curl

  checks = {
    qbittorrent = curl "http://127.0.0.1:5656/api/v2/app/version";
    qui = curl "http://127.0.0.1:7476/qui/health";
    prowlarr = curl "http://127.0.0.1:9696/prowlarr/ping";
    sonarr = curl "http://127.0.0.1:8989/sonarr/ping";
    radarr = curl "http://127.0.0.1:7878/radarr/ping";
    bazarr = curl "http://127.0.0.1:6767/bazarr/api/system/ping";
    jellyfin = curl "http://127.0.0.1:8096/health";
    seerr = wget "http://127.0.0.1:5055/api/v1/status";
    jellystat = wget "http://127.0.0.1:3000/";
    jellystat-db = "pg_isready -U jellystat -d jfstat";
  };
in
{
  # Added to each container's extraOptions (lists merge).
  virtualisation.oci-containers.containers = lib.mapAttrs (_: cmd: {
    extraOptions = [
      "--health-cmd=${cmd}"
      "--health-interval=1m"
      "--health-timeout=30s"
      "--health-start-period=5m" # first start (migrations, scans) can be slow
      "--health-retries=3"
      "--health-on-failure=restart"
    ];
  }) checks;

  # qbittorrent runs in gluetun's network namespace: when gluetun restarts,
  # that namespace is gone and qbittorrent is left with no network. Stop and
  # start it together with gluetun.
  systemd.services.podman-qbittorrent = {
    bindsTo = [ "podman-gluetun.service" ];
    partOf = [ "podman-gluetun.service" ];
  };
}
