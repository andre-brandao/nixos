# Decluttarr: removes stalled / dead downloads from the sonarr and radarr
# queues. Each removal deletes the torrent in qbittorrent, blocklists the
# release and starts a search for another one.
#
# A download is removed after `max_strikes` checks in a row flag it, one check
# per `timer` minutes (3 x 10 min = ~30 min). Tag a torrent "Keep" in
# qbittorrent to protect it. Logs: podman logs decluttarr
#
# Config is all here (no UI): rendered by sops (arr and qbit API keys) and
# mounted as /app/config/config.yaml. JSON is valid YAML. Jobs run when listed.
# Options: https://github.com/ManiMatter/decluttarr#explanation-of-the-settings
{ config, ... }:
let
  ph = config.sops.placeholder;

  settings = {
    general = {
      log_level = "INFO";
      test_run = false;
      timer = 10;
    };
    job_defaults.max_strikes = 3;
    jobs = {
      remove_stalled = true; # stalled, no connections
      remove_metadata_missing = true; # stuck fetching metadata
      remove_failed_downloads = true;
      remove_orphans = true; # media deleted from the arr after the grab
      # Skips non-video files in a torrent while it downloads; a torrent with
      # nothing left (fake episodes packed as .rar/.7z/.iso with an .exe
      # inside) is removed and blocklisted. No keep_archives: public trackers
      # don't pack real episodes, so archives here are the malware pattern.
      remove_bad_files = true;
      # Completed downloads sonarr/radarr refuse to import.
      remove_failed_imports.message_patterns = [
        "*Found potentially dangerous file with extension*"
        "Invalid video file*"
        "No files found are eligible for import*"
      ];
    };
    instances = {
      sonarr = [
        {
          base_url = "http://sonarr:8989/sonarr";
          api_key = ph.sonarr_key;
        }
      ];
      radarr = [
        {
          base_url = "http://radarr:7878/radarr";
          api_key = ph.radarr_key;
        }
      ];
    };
    download_clients.qbittorrent = [
      {
        base_url = "http://gluetun:5656"; # qbittorrent lives in gluetun's netns
        name = "qBittorrent_VPN"; # must match the download client name in sonarr/radarr
        # API key, not username/password: decluttarr's login session expires
        # and it doesn't log in again (intermittent 403s).
        api_key = ph.qbit_api_key;
      }
    ];
  };
in
{
  sops.secrets.qbit_api_key = { };

  sops.templates."decluttarr.yaml" = {
    content = builtins.toJSON settings;
    owner = "andre"; # uid 1000, the container's PUID
    restartUnits = [ "podman-decluttarr.service" ];
  };

  # Joins the arrflix network; arr.nix orders every container after it and the
  # media mount.
  virtualisation.oci-containers.containers.decluttarr = {
    image = "ghcr.io/manimatter/decluttarr:v2.2.0";
    networks = [ "arrflix" ];
    environment = {
      PUID = "1000";
      PGID = "1000";
      TZ = config.time.timeZone;
    };
    volumes = [ "${config.sops.templates."decluttarr.yaml".path}:/app/config/config.yaml:ro" ];
  };
}
