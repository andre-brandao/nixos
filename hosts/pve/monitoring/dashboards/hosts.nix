# Every NixOS VM's node exporter (modules/nixos/pve-vm.nix), aggregated:
# totals on top, one row per VM, then the VMs side by side over time.
# Drill into one VM: the "Node Exporter Full" dashboard.
{ d, ... }:
let
  node = ''job="node"'';
  idle = ''node_cpu_seconds_total{${node},mode="idle"}'';
  # real interfaces and disks only (not loopback, bridges, tunnels, LVM, zram)
  nic = ''${node},device!~"lo|veth.*|podman.*|docker.*|br-.*|cni.*|tailscale.*"'';
  disk = ''${node},device!~"dm-.*|loop.*|sr.*|zram.*"'';
  root = ''${node},mountpoint="/"'';

  # per VM, as 0..1
  cpu = "1 - avg by (instance) (rate(${idle}[5m]))";
  memory = "1 - node_memory_MemAvailable_bytes{${node}} / node_memory_MemTotal_bytes{${node}}";
  rootDisk = "1 - node_filesystem_avail_bytes{${root}} / node_filesystem_size_bytes{${root}}";
  diskWait = "rate(node_pressure_io_waiting_seconds_total{${node}}[5m])";

  ioSteps = [
    { color = "green"; value = null; }
    { color = "orange"; value = 0.1; }
    { color = "red"; value = 0.3; }
  ];
in
d.dashboard {
  uid = "hosts";
  title = "Hosts";
  panels = [
    (d.row "All VMs" 0)
    (d.stat "VMs up" (d.pos 0 1 4 4) "count(up{${node}} == 1)" d.red0green1)
    (d.stat "Failed services" (d.pos 4 1 4 4)
      ''sum(node_systemd_unit_state{${node},state="failed"})'' d.green0red1)
    (d.set { fieldConfig.defaults.unit = "percentunit"; } (d.stat "CPU (all VMs)" (d.pos 8 1 4 4)
      "1 - sum(rate(${idle}[5m])) / count(${idle})" d.loadSteps))
    (d.set { fieldConfig.defaults.unit = "percentunit"; } (d.stat "Memory (all VMs)" (d.pos 12 1 4 4)
      "1 - sum(node_memory_MemAvailable_bytes{${node}}) / sum(node_memory_MemTotal_bytes{${node}})" d.loadSteps))
    (d.set { fieldConfig.defaults.unit = "Bps"; } (d.stat "Network (in + out)" (d.pos 16 1 4 4)
      "sum(rate(node_network_receive_bytes_total{${nic}}[5m])) + sum(rate(node_network_transmit_bytes_total{${nic}}[5m]))" d.neutral))
    (d.set { fieldConfig.defaults.unit = "Bps"; } (d.stat "Disk (read + write)" (d.pos 20 1 4 4)
      "sum(rate(node_disk_read_bytes_total{${disk}}[5m])) + sum(rate(node_disk_written_bytes_total{${disk}}[5m]))" d.neutral))

    (d.set { options.sortBy = [ { displayName = "Host"; desc = false; } ]; } (d.summaryTable {
      title = "Per VM";
      gridPos = d.pos 0 5 24 8;
      key = "instance";
      labels = "count by (instance) (node_uname_info{${node}})";
      rename.instance = "Host";
      columns = [
        (d.column "Up for" "max by (instance) (time() - node_boot_time_seconds{${node}})" // { unit = "dtdurations"; })
        (d.column "Cores" "count by (instance) (${idle})")
        (d.column "CPU" cpu // { unit = "percentunit"; steps = d.loadSteps; })
        (d.column "Load (5m)" "max by (instance) (node_load5{${node}})")
        (d.column "Memory" "max by (instance) (node_memory_MemTotal_bytes{${node}})" // { unit = "bytes"; })
        (d.column "Memory used" "max by (instance) (${memory})" // { unit = "percentunit"; steps = d.loadSteps; })
        (d.column "Root disk used" "max by (instance) (${rootDisk})" // { unit = "percentunit"; steps = d.loadSteps; })
        (d.column "Disk wait" "max by (instance) (${diskWait})" // { unit = "percentunit"; steps = ioSteps; })
        (d.column "Failed services" ''sum by (instance) (node_systemd_unit_state{${node},state="failed"})'' // { steps = d.green0red1; })
      ];
    }))

    (d.row "Over time" 13)
    (d.graph "CPU" (d.pos 0 14 12 8) "percentunit" [ (d.q cpu "{{instance}}") ])
    (d.graph "Memory used" (d.pos 12 14 12 8) "percentunit" [ (d.q memory "{{instance}}") ])
    (d.graph "Network in" (d.pos 0 22 12 8) "Bps" [
      (d.q "sum by (instance) (rate(node_network_receive_bytes_total{${nic}}[5m]))" "{{instance}}")
    ])
    (d.graph "Network out" (d.pos 12 22 12 8) "Bps" [
      (d.q "sum by (instance) (rate(node_network_transmit_bytes_total{${nic}}[5m]))" "{{instance}}")
    ])
    (d.graph "Disk read + write" (d.pos 0 30 12 8) "Bps" [
      (d.q "sum by (instance) (rate(node_disk_read_bytes_total{${disk}}[5m]) + rate(node_disk_written_bytes_total{${disk}}[5m]))" "{{instance}}")
    ])
    # share of time tasks wait on disk: the pve SSD pool (PLAN.md Phase 5)
    (d.graph "Disk wait (I/O pressure)" (d.pos 12 30 12 8) "percentunit" [ (d.q diskWait "{{instance}}") ])
    # load per core: above 1 means more work than CPUs
    (d.graph "Load per core (5m)" (d.pos 0 38 12 8) "none" [
      (d.q "node_load5{${node}} / on (instance) count by (instance) (${idle})" "{{instance}}")
    ])
    (d.graph "Root disk used" (d.pos 12 38 12 8) "percentunit" [ (d.q rootDisk "{{instance}}") ])

    (d.row "Problems" 46)
    (d.table "Failed systemd services" (d.pos 0 47 24 6)
      ''node_systemd_unit_state{${node},state="failed"} == 1'' [ "instance" "name" ])
  ];
}
