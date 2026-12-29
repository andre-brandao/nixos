# Networks, ports and reserved addresses. Overview: ../README.md
locals {
  wan  = "ether1" # modem
  mgmt = "ether5" # emergency port, never in the bridge

  # router is always .1; pool = first and last address given by DHCP
  vlans = {
    prod = { id = 10, net = "10.10.10", pool = ["100", "239"] }
    dev  = { id = 20, net = "10.10.20", pool = ["100", "239"] }
    dmz  = { id = 30, net = "10.10.30", pool = ["100", "239"] }
    home = { id = 40, net = "192.168.40", pool = ["50", "239"] }
    iot  = { id = 50, net = "192.168.50", pool = ["100", "239"] }
  }

  # each port's own network (untagged), plus VLANs it also carries tagged
  ports = {
    ether2 = { vlan = "prod", tagged = ["dev", "dmz", "home"] } # Proxmox vmbr1 (eno4); home is for home-assistant
    ether3 = { vlan = "home", tagged = [] }                     # Wi-Fi router (AP mode)
    ether4 = { vlan = "iot", tagged = [] }                      # free, for an IoT access point
  }

  # reserved addresses; Proxmox is 10.10.10.10, set on the machine itself
  leases = {
    truenas  = { vlan = "prod", mac = "BC:24:11:73:4C:48", ip = "10.10.10.11" }
    bambuddy = { vlan = "prod", mac = "BC:24:11:DB:9E:17", ip = "10.10.10.73" }
    printer  = { vlan = "home", mac = "EC:B5:0A:2A:52:C4", ip = "192.168.40.77" }
  }
}
