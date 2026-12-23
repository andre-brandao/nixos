{
  # The Micron 2300 drops off the PCIe bus (CSTS=0xffffffff) and panics the
  # kernel; keep the drive and its link out of low-power states.
  boot.kernelParams = [
    "nvme_core.default_ps_max_latency_us=0"
    "pcie_aspm.policy=performance"
  ];

  services.smartd.enable = true;
}
