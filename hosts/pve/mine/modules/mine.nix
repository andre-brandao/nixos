{
  pkgs,
  inputs,
  lib,
  config,
  ...
}:
let
  # The one place to bump the game version: picks the Fabric server package
  # and goes into the server-list description. Mods still need bumping by hand.
  mcVersion = "26.3";

  # Shared by every instance; each lives in ${dataDir}/<server name>.
  operators = {
    "Andre_Brandao" = {
      uuid = "73a7cbb8-906c-4833-9abc-d4f5d50196ce";
      bypassesPlayerLimit = true;
      level = 3;
    };
  };
  # Written to whitelist.json. Everyone who ever joined the 1.21.11 server
  # (its usercache.json + world/playerdata). Matched by UUID, so renames are fine.
  whitelist = {
    Andre_Brandao = "73a7cbb8-906c-4833-9abc-d4f5d50196ce";
    BFC11 = "459ab1f4-e8d8-4d5b-bd27-bd48419f636a";
    LuccaMS = "7376d6f3-441f-4dfc-91c3-8159c9105eb1";
    Hulk_Paraiba = "3df2e9ea-896b-4e98-904c-65198b15225f";
    lbranog = "79d7fedb-6bc5-42d2-883b-f46e96e20bfc";
    BrenoGaiz = "11e3dcec-d05e-401e-84cd-b32ff4459f6e";
    TeagoBoeno88 = "15cc7051-f03f-4f64-be09-d0a6a37c4d77";
  };

  # Server-list text. server.properties is written verbatim, and Java reads
  # \uXXXX escapes in it, so section signs (color codes) and the line break
  # stay plain ASCII here. Codes: https://minecraft.wiki/w/Formatting_codes
  c = code: "\\u00A7${code}";
  dot = "\\u00B7";
  motd = lib.concatStrings [
    "${c "2"}${c "l"}Turtle ${c "a"}${c "l"}Mine${c "r"} ${c "8"}${dot} ${c "7"}survival with friends"
    "\\n"
    "${c "e"}Minecraft ${mcVersion} ${c "8"}${dot} ${c "b"}Fabric ${c "8"}${dot} ${c "6"}hard mode"
  ];

  serverProperties = {
    server-port = 25565;
    difficulty = 3;
    gamemode = 0;
    max-players = 10;
    inherit motd;
    # 26.x turns the whitelist on when the key is missing; keep it open.
    white-list = false;
    # allow-cheats = false;
    spawn-protection = 1;
    enable-rcon = true;
    "rcon.password" = "turtle";
    simulation-distance = 5;
    view-distance = 10;
  };
  # VM has 16G and no disk swap. A 12G heap left the kernel ~1G for page cache
  # (region files), so chunk loads stalled on reclaim. Spark showed no old-gen
  # GCs, so 10G is plenty. Standard G1 tuning for MC; AlwaysPreTouch commits
  # the whole heap at start so memory use is fixed instead of creeping up.
  jvmOpts = lib.concatStringsSep " " [
    "-Xms10G"
    "-Xmx10G"
    "-XX:+UseG1GC"
    "-XX:+ParallelRefProcEnabled"
    "-XX:MaxGCPauseMillis=200"
    "-XX:+DisableExplicitGC"
    "-XX:+AlwaysPreTouch"
  ];

  # 64x64 server-list icon: a 16x16 pixel-art turtle, scaled up without blur.
  serverIcon =
    let
      palette = {
        B = "#7EC8E3"; # sky
        k = "#1B3A1F"; # outline
        G = "#2E7D32"; # shell
        g = "#4CAF50"; # shell highlight
        S = "#8D6E3F"; # shell rim
        s = "#9CCC65"; # skin
        e = "#000000"; # eye
        H = "#5DAB3A"; # grass
        h = "#4A8C2C";
        D = "#8B5A2B"; # dirt
        d = "#6F4520";
      };
      rows = [
        "BBBBBBBBBBBBBBBB"
        "BBBBBBBBBBBBBBBB"
        "BBBBBBBBBBBBBBBB"
        "BBBBBkkkkkBBBBBB"
        "BBBBkGgGgGkBBBBB"
        "BBBkGgGgGgGkBkkB"
        "BBkGgGgGgGgGkssk"
        "BkGgGgGgGgGgGsek"
        "BkSSSSSSSSSSSssk"
        "BBkkkkkkkkkkkkkB"
        "BBBksskBBBksskBB"
        "BBBkkkkBBBkkkkBB"
        "HHHHHHHHHHHHHHHH"
        "HhHHhHHHhHHhHHHh"
        "DDDDDDDDDDDDDDDD"
        "DdDDDdDDDDdDDDdD"
      ];
      xpm = pkgs.writeText "turtle.xpm" ''
        /* XPM */
        static char *turtle[] = {
        "16 16 ${toString (lib.length (lib.attrNames palette))} 1",
        ${lib.concatStrings (lib.mapAttrsToList (ch: col: "\"${ch} c ${col}\",\n") palette)}${
          lib.concatMapStringsSep ",\n" (r: assert lib.stringLength r == 16; "\"${r}\"") rows
        }
        };
      '';
    in
    pkgs.runCommand "server-icon.png" { nativeBuildInputs = [ pkgs.imagemagick ]; } ''
      magick ${xpm} -filter point -resize 64x64 png32:$out
    '';

  modrinth = url: sha512: pkgs.fetchurl { inherit url sha512; };
in
{
  imports = [
    inputs.nix-minecraft.nixosModules.minecraft-servers
  ];

  nixpkgs.overlays = [ inputs.nix-minecraft.overlay ];

  # FabricExporter (mod below) metrics, scraped by the monitoring VM
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 25585 ];

  # Minecraft server settings
  services.minecraft-servers = {
    enable = true;
    eula = true;
    # Console = tmux at /run/minecraft/<name>.sock; andre's Rex session
    # attaches to it, see rex-console.nix.
    managementSystem = {
      tmux.enable = true;
      # systemd-socket.enable = true;
    };
    dataDir = "/srv/minecraft";
    openFirewall = true;
    servers = {
      # Current server. World was copied from fabric-moded-1_21_11.
      fabric-26_3 = {
        enable = true;
        # 26.x needs Java 25; nix-minecraft's fabric servers still default to 21.
        # Drop the override once this is fixed upstream:
        # https://github.com/Infinidoge/nix-minecraft/issues/211
        package = pkgs.fabricServers."fabric-${lib.replaceStrings [ "." ] [ "_" ] mcVersion}".override {
          jre_headless = pkgs.jdk25_headless;
        };
        inherit operators whitelist serverProperties jvmOpts;
        files."server-icon.png" = serverIcon;
        symlinks.mods = pkgs.linkFarmFromDrvs "mods" [
          (modrinth "https://cdn.modrinth.com/data/P7dR8mSH/versions/nhe4QKNC/fabric-api-0.169.0%2B26.3.jar" "de3cf06d71059aeaf57f8e24ef32ca32316ef0d97b499998797807c30d87509868dad221d752658d50f0a4940342cd4dbe11ded3aa7a04b8c9c3c2c2c86b6772")
          (modrinth "https://cdn.modrinth.com/data/gvQqBUqZ/versions/W9og9eYF/lithium-fabric-0.26.6%2Bmc26.3.jar" "4c607a6088867b424d3b1ada329dc073090c617f85ca4eb8311bf415e57a499d4c0b02d6fbe3a54cadbe57b36cca6e16871371982dc4316bf37075fa95558403")
          # Metrics for the monitoring VM (Prometheus, :25585 on the
          # tailnet): players, entities, chunks, JVM; TPS/MSPT via Spark.
          # Defaults are fine; config/exporter.properties is made on first start.
          (modrinth "https://cdn.modrinth.com/data/dbVXHSlv/versions/oWz8OvaM/fabricexporter-26.3-1.0.23.jar" "4c9bb2b822bc09e227d05426221ebe6c0943e74d75bd877c341867d4733060f1c95520ee766cf034571abb2d589fec3fe12f411e44bd0c7d8da361e513d1e5c2")
          # Also a profiler: /spark profiler, /spark tps in game
          (modrinth "https://cdn.modrinth.com/data/l6YH9Als/versions/e3hsPc1o/spark-1.10.187-fabric.jar" "c74bf5d5a16b2445ec6ea717eac756412b272a8015e91f91a7bf5a27e6f2f99c4a11878d434510f941f37b0344b3a7d1ba0dd6c34e80642762c48fb6e9a93894")
          (modrinth "https://cdn.modrinth.com/data/swbUV1cr/versions/a0AceKdM/bluemap-5.30-fabric.jar" "f50dfd146e5ee74300cf3170ab6868e407cdcbe6804ca499680e749a966e34fe859e90f72e49efd8549c9dcb632df8506380e3746d5a00cfabd0c06a12e5271e")
          # Server-side memory savings (fewer duplicate block-state objects).
          (modrinth "https://cdn.modrinth.com/data/uXXizFIs/versions/d5ddUdiB/ferritecore-9.0.0-fabric.jar" "d81fa97e11784c19d42f89c2f433831d007603dd7193cee45fa177e4a6a9c52b384b198586e04a0f7f63cd996fed713322578bde9a8db57e1188854ae5cbe584")
          # Worldgen mods: only for fresh chunks, and they change terrain at
          # the border with existing chunks.
          # (modrinth "https://cdn.modrinth.com/data/DjLobEOy/versions/vHZIKy6e/t_and_t-fabric-neoforge-1.13.13.jar" "bd0469d23a80d1bbbb0a3696b3c1a62f90cc5ad16e4cc58fe9e0e08e7453c3015ff7619b1d429106a034279b46fe909a0962b6dc9e970920f717fc518d9e292d")
          # (modrinth "https://cdn.modrinth.com/data/lWDHr9jE/versions/rKBGygwM/tectonic-3.1.0%2Bbeta2-fabric-26.3.jar" "e91888863558781746b3708809ae09e67c14bec6cfefd633f1c9eaf2d19ad7dc9a4bcbab6ff25024e33741e8af51579ca0accbd92df66beb855060934f4820dc")
        ];
      };

      # Previous server, kept for rollback; uncomment (and disable
      # the one above) to go back. Its data stays in
      # /srv/minecraft/fabric-moded-1_21_11. Same port as above, so only
      # one of the two can be enabled.
      # fabric-moded-1_21_11 = {
      #   enable = true;
      #   package = pkgs.fabricServers.fabric-1_21_11;
      #   inherit operators serverProperties jvmOpts;
      #   symlinks.mods = pkgs.linkFarmFromDrvs "mods" [
      #     (modrinth "https://cdn.modrinth.com/data/P7dR8mSH/versions/gB6TkYEJ/fabric-api-0.140.2%2B1.21.11.jar" "sha512-r0RleX2AQBAhpq78jFRyAOfA+MrhNCmb8/r7wxD6gfBVJGsGFPwOA3U49KhE5VqtMKv6PGdGBCKFPfxCbwhtAA==")
      #     (modrinth "https://cdn.modrinth.com/data/gvQqBUqZ/versions/gl30uZvp/lithium-fabric-0.21.2%2Bmc1.21.11.jar" "sha512-lGJVEAE+DarxwuK22KRjyTL/YiD5G6WwzV+GhlghXwRtlNB7NGVmD1dsTcJ6WqGD373ByTA/EYlLWyWh3Gw7tg==")
      #     (modrinth "https://cdn.modrinth.com/data/dbVXHSlv/versions/D7LrQrIU/fabricexporter-1.0.20.jar" "7d6ac1aabaf22a62f331735670db15cb0d66e9bc06aa2f94a65c6f01877e27fbc498ae9d6e305aa307aa3b91b317df6ee3ae843bfc380e6d1a9486b8e331b6bf")
      #     (modrinth "https://cdn.modrinth.com/data/l6YH9Als/versions/gonLOAU1/spark-1.10.170-fabric.jar" "7460ac92a1241f373238b7afe3c9e8dc67101d3cc6d95322f9a86b7db4dc3be5da5e3ce80ad9653bff682f796a79cd8384851e0ed757b468f2f52b6bde71cb00")
      #     (modrinth "https://cdn.modrinth.com/data/swbUV1cr/versions/gpuTeXXq/bluemap-5.15-fabric.jar" "sha512-PKFnu77123wZE0S7LSJgw221AhU2aZxvSj2HrHaUwEBy7VCnMVYiMl8j0YaTGXi2s0/j2sQCZF3aSf8yTxEwPg==")
      #   ];
      # };
    };
  };

}
