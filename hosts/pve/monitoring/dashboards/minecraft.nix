# Minecraft server on `mine` (Fabric). Metrics come from the FabricExporter
# mod (players, entities, chunks, JVM) and Spark (TPS, MSPT); see
# hosts/pve/mine/modules/mine.nix. The VM itself: node exporter.
#
# Healthy server: 20 TPS, MSPT under 50 (one tick = 50 ms at 20 TPS).
{ d, ... }:
let
  mc = ''job="minecraft"'';
  vm = ''instance="mine"'';
  bluemap = "https://mine-map.adob.dev/"; # BlueMap mod's web map
in
d.dashboard {
  uid = "minecraft";
  title = "Minecraft";
  links = [ (d.link "BlueMap" bluemap) ];
  panels = [
    (d.row "Server" 0)
    (d.set d.onlineStatus (d.stat "Status" (d.pos 0 1 4 4) "up{${mc}}" d.red0green1))
    (d.withLink "Open BlueMap (where they are)" bluemap
      (d.stat "Players online" (d.pos 4 1 4 4) "sum(minecraft_players_online)" d.neutral))
    (d.set { fieldConfig.defaults.decimals = 1; } (d.stat "TPS" (d.pos 8 1 4 4) "minecraft_tps" [
      { color = "red"; value = null; }
      { color = "orange"; value = 15; }
      { color = "green"; value = 19; }
    ]))
    (d.set { fieldConfig.defaults.unit = "ms"; } (d.stat "MSPT (avg)" (d.pos 12 1 4 4) ''minecraft_mspt{type="mean"}'' [
      { color = "green"; value = null; }
      { color = "orange"; value = 40; }
      { color = "red"; value = 50; }
    ]))
    (d.stat "Entities" (d.pos 16 1 4 4) "sum(minecraft_entities)" d.neutral)
    (d.stat "Loaded chunks" (d.pos 20 1 4 4) "sum(minecraft_loaded_chunks)" d.neutral)

    (d.set { fieldConfig.defaults = { min = 0; max = 20; }; } (d.graph "Tick rate (TPS)" (d.pos 0 5 12 8) "none" [
      (d.q "minecraft_tps" "TPS")
    ]))
    # min / mean / max over the last minute; past 50 ms the server falls behind
    (d.graph "Tick time (MSPT)" (d.pos 12 5 12 8) "ms" [ (d.q "minecraft_mspt" "{{type}}") ])

    (d.row "World" 13)
    (d.graph "Players by world" (d.pos 0 14 8 8) "none" [
      (d.q "sum by (world) (minecraft_players_online)" "{{world}}")
    ])
    (d.graph "Loaded chunks by world" (d.pos 8 14 8 8) "none" [
      (d.q "sum by (world) (minecraft_loaded_chunks)" "{{world}}")
    ])
    # status = someone's server list pinged us; login = someone joined
    (d.graph "Connections per hour" (d.pos 16 14 8 8) "none" [
      (d.q "sum by (type) (increase(minecraft_handshakes_total[1h]))" "{{type}}")
    ])
    (d.bars "Entities by type (top 15)" (d.pos 0 22 12 10) "none" [
      (d.q "topk(15, sum by (type) (minecraft_entities))" "{{type}}")
    ])
    (d.graph "Entities by group" (d.pos 12 22 12 10) "none" [
      (d.q "sum by (group) (minecraft_entities)" "{{group}}")
    ])

    (d.row "JVM and VM" 32)
    (d.graph "Java heap" (d.pos 0 33 8 8) "bytes" [
      (d.q ''jvm_memory_bytes_used{${mc},area="heap"}'' "used")
      (d.q ''jvm_memory_bytes_max{${mc},area="heap"}'' "max")
    ])
    # share of wall time spent in garbage collection
    (d.graph "GC time" (d.pos 8 33 8 8) "percentunit" [
      (d.q "rate(jvm_gc_collection_seconds_sum{${mc}}[5m])" "{{gc}}")
    ])
    (d.graph "CPU (cores busy)" (d.pos 16 33 8 8) "none" [
      (d.q "rate(process_cpu_seconds_total{${mc}}[5m])" "server")
      (d.q ''count(node_cpu_seconds_total{${vm},mode="idle"}) - sum(rate(node_cpu_seconds_total{${vm},mode="idle"}[5m]))'' "whole VM")
    ])
    (d.graph "VM memory" (d.pos 0 41 12 8) "bytes" [
      (d.q "node_memory_MemTotal_bytes{${vm}} - node_memory_MemAvailable_bytes{${vm}}" "used")
      (d.q "node_memory_MemTotal_bytes{${vm}}" "total")
    ])
    # world saves and chunk loading wait on the (slow) pve disk pool
    (d.graph "Disk wait (I/O pressure)" (d.pos 12 41 12 8) "percent" [
      (d.q "100 * rate(node_pressure_io_waiting_seconds_total{${vm}}[5m])" "waiting")
    ])
  ];
}
