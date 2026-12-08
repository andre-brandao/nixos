# Recyclarr: syncs TRaSH Guides quality profiles, custom formats and quality
# definitions into Sonarr/Radarr (daily timer). It only creates/updates
# profiles and formats; it never touches media or deletes profiles.
# Run by hand: sudo systemctl start recyclarr && sudo journalctl -u recyclarr -f
#
# Profiles:
#   Radarr  "HD Bluray + WEB"      default; 1080p, falls back to 720p/SD/DVD
#                                  for old movies and upgrades when 1080p appears
#   Radarr  "[Anime] Remux-1080p"  assign per movie
#   Sonarr  "WEB-1080p"            default; same fallback for old shows
#   Sonarr  "[Anime] Remux-1080p"  for series with Series Type = Anime
#
# Language (all profiles, local custom formats below):
#   - releases with neither the original language nor Portuguese are rejected
#     (foreign dubs). Portuguese is let through because *arr often parses a
#     Brazilian DUAL release as Portuguese only.
#   - Portuguese + DUAL/MULTi releases (original + PT-BR audio) score above
#     every release-group tier, so they win when they exist.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  secret = name: { _secret = config.sops.secrets.${name}.path; };

  ids = {
    notOriginalOrPt = "c6e432cac22fe37f2618c6732b5702b9";
    ptDualAudio = "b83b61ec6b8d31915cce0ac262095295";
    radarrHd = "d1d67249d3890e49bc12e275d989a7e9"; # HD Bluray + WEB
    radarrAnime = "722b624f9af1e492284c4bc842153a38"; # [Anime] Remux-1080p
    sonarrWeb = "72dae194fc92bf828f32cde7744e51a1"; # WEB-1080p
    sonarrAnime = "20e0fc959f1f1704bed501f23bdae76f"; # [Anime] Remux-1080p
  };
  ptDualScore = 2000; # guide tiers top out at 1800

  lang = value: negate: name: {
    inherit name negate;
    implementation = "LanguageSpecification";
    required = negate; # negated: all must hold (AND); positive: any (OR)
    fields.value = value;
  };

  # Language IDs differ per app: Portuguese (Brazil) is 30 in Radarr, 33 in Sonarr.
  customFormats =
    ptBr:
    pkgs.linkFarm "recyclarr-cf" [
      {
        name = "not-original-or-portuguese.json";
        path = pkgs.writeText "cf.json" (
          builtins.toJSON {
            trash_id = ids.notOriginalOrPt;
            trash_scores.default = -10000;
            name = "Language: Not Original or Portuguese";
            includeCustomFormatWhenRenaming = false;
            specifications = [
              (lang (-2) true "Not Original")
              (lang ptBr true "Not Portuguese (Brazil)")
              (lang 18 true "Not Portuguese")
            ];
          }
        );
      }
      {
        name = "portuguese-dual-audio.json";
        path = pkgs.writeText "cf.json" (
          builtins.toJSON {
            trash_id = ids.ptDualAudio;
            trash_scores.default = ptDualScore;
            name = "Portuguese Dual Audio";
            includeCustomFormatWhenRenaming = false;
            specifications = [
              (lang ptBr false "Portuguese (Brazil)")
              (lang 18 false "Portuguese")
              {
                name = "DUAL/MULTi";
                implementation = "ReleaseTitleSpecification";
                negate = false;
                required = true;
                fields.value = ''\b(DUAL|MULTi)(\b|\d)'';
              }
            ];
          }
        );
      }
    ];

  settings = (pkgs.formats.yaml { }).generate "recyclarr-settings.yml" {
    resource_providers = [
      {
        name = "local-radarr";
        type = "custom-formats";
        service = "radarr";
        path = "${customFormats 30}";
      }
      {
        name = "local-sonarr";
        type = "custom-formats";
        service = "sonarr";
        path = "${customFormats 33}";
      }
    ];
  };

  # Highest first. Unlisted qualities are added disabled.
  q = name: { inherit name; };
  qg = name: qualities: { inherit name qualities; };

  languageFormats = profiles: [
    {
      trash_ids = [
        ids.notOriginalOrPt
        ids.ptDualAudio
      ];
      assign_scores_to = map (trash_id: { inherit trash_id; }) profiles;
    }
  ];
in
{
  services.recyclarr = {
    enable = true;
    schedule = "daily";
    configuration = {
      radarr.movies = {
        base_url = "http://127.0.0.1:7878/radarr";
        api_key = secret "radarr_key";
        quality_definition.type = "movie";
        quality_profiles = [
          {
            trash_id = ids.radarrHd;
            reset_unmatched_scores.enabled = true;
            qualities = [
              (q "Bluray-1080p")
              (qg "WEB 1080p" [ "WEBRip-1080p" "WEBDL-1080p" ])
              (q "Bluray-720p")
              (qg "WEB 720p" [ "WEBRip-720p" "WEBDL-720p" ])
              (q "Bluray-576p")
              (q "Bluray-480p")
              (qg "WEB 480p" [ "WEBRip-480p" "WEBDL-480p" ])
              (q "DVD")
            ];
          }
          {
            trash_id = ids.radarrAnime;
            reset_unmatched_scores.enabled = true;
          }
        ];
        # Golden Rule HD: no x265 at 1080p, keeps files easy to transcode
        # on the old Xeon (no AVX2, no GPU).
        custom_format_groups.add = [
          { trash_id = "f8bf8eab4617f12dfdbd16303d8da245"; }
        ];
        custom_formats = languageFormats [
          ids.radarrHd
          ids.radarrAnime
        ];
      };

      sonarr.series = {
        base_url = "http://127.0.0.1:8989/sonarr";
        api_key = secret "sonarr_key";
        quality_definition.type = "series";
        quality_profiles = [
          {
            trash_id = ids.sonarrWeb;
            reset_unmatched_scores.enabled = true;
            qualities = [
              (qg "WEB 1080p" [ "WEBRip-1080p" "WEBDL-1080p" ])
              (q "Bluray-1080p")
              (qg "WEB 720p" [ "WEBRip-720p" "WEBDL-720p" ])
              (q "Bluray-720p")
              (q "Bluray-576p")
              (qg "WEB 480p" [ "WEBRip-480p" "WEBDL-480p" ])
              (q "Bluray-480p")
              (q "DVD")
            ];
          }
          {
            trash_id = ids.sonarrAnime;
            reset_unmatched_scores.enabled = true;
          }
        ];
        custom_format_groups.add = [
          { trash_id = "158188097a58d7687dee647e04af0da3"; } # Golden Rule HD
        ];
        custom_formats = languageFormats [
          ids.sonarrWeb
          ids.sonarrAnime
        ];
      };
    };
  };

  systemd.services.recyclarr = {
    # settings.yml (resource providers) is not managed by the NixOS module.
    preStart = lib.mkAfter ''
      ln -sfn ${settings} /var/lib/recyclarr/settings.yml
    '';
    after = [
      "podman-sonarr.service"
      "podman-radarr.service"
    ];
    wants = [
      "podman-sonarr.service"
      "podman-radarr.service"
    ];
  };
}
