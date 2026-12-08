locals {
  host        = "monitoring"
  target_host = proxmox_virtual_environment_vm.nixos_vm.ipv4_addresses[1][0]
  key_script  = abspath("${path.module}/../../../../scripts/pve-host-key.sh")
}

# SSH host key for the VM + its sops recipient (.sops.yaml rule, secrets.yaml
# re-encrypted). Runs before the system build, which consumes its result.
data "external" "host_key" {
  program = [local.key_script, local.host]
}

resource "proxmox_virtual_environment_vm" "nixos_vm" {
  name        = "monitoring"
  tags        = ["terraform", "nixos", "monitoring"]
  node_name   = "pve"
  description = "NixOS monitoring (prometheus + grafana)"
  boot_order  = ["scsi0", "ide2"]
  # one controller per disk so iothread works
  scsi_hardware = "virtio-scsi-single"

  agent {
    enabled = true
  }

  cpu {
    cores   = 2
    sockets = 1
    type    = "host"
  }

  memory {
    dedicated = 1024 * 4
  }

  operating_system {
    type = "l26"
  }

  disk {
    datastore_id = "local-zfs"
    file_format  = "raw"
    interface    = "scsi0"
    size         = 50
    ssd          = true # guest sees an SSD (no rotational I/O scheduling)
    discard      = "on" # guest TRIM frees space in the zvol
    iothread     = true
  }

  cdrom {
    file_id   = "local:iso/nixos-minimal-25.11.20251209.09eb77e-x86_64-linux.iso"
    interface = "ide2"
  }

  lifecycle {
    # the install ISO only matters for the first boot; Proxmox refuses to
    # swap a CD that is in boot_order, so never touch it after install
    ignore_changes = [cdrom]
  }

  network_device {
    bridge = "vmbr0"
  }

  on_boot = true
}


module "system-build" {
  source = "github.com/nix-community/nixos-anywhere//terraform/nix-build"
  # references the host key result so the build waits for secrets.yaml re-encryption
  attribute = "../../../../#nixosConfigurations.pve-${data.external.host_key.result.host}.config.system.build.toplevel"
}


module "disko" {
  source    = "github.com/nix-community/nixos-anywhere//terraform/nix-build"
  attribute = "../../../../#nixosConfigurations.pve-${local.host}.config.system.build.diskoScript"
}


module "install" {
  source            = "github.com/nix-community/nixos-anywhere//terraform/install"
  nixos_system      = module.system-build.result.out
  nixos_partitioner = module.disko.result.out
  target_host       = local.target_host
  target_user       = "andre"

  # Puts the pre-generated host key at /etc/ssh/ssh_host_ed25519_key.
  extra_files_script = local.key_script
  extra_environment = {
    PVE_HOST          = local.host
    PVE_HOST_KEY_MODE = "extra-files"
  }
}


module "nixos-rebuild" {
  depends_on = [
    module.install
  ]
  source       = "github.com/nix-community/nixos-anywhere//terraform/nixos-rebuild"
  nixos_system = module.system-build.result.out
  target_host  = local.target_host
  target_user  = "andre"
}

output "machine_ip" {
  value = proxmox_virtual_environment_vm.nixos_vm.ipv4_addresses[1][0]
}
