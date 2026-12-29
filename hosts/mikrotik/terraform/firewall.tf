# Who can talk to whom. Rules run top to bottom, and the first match wins.
# The comment is the rule's name: it must be unique, and it shows up on the router.
locals {
  # these only get the internet, plus DNS and DHCP from the router
  restricted = ["prod", "dev", "dmz", "iot"]

  # traffic to the router itself
  input_rules = concat(
    [
      { action = "accept", comment = "in: replies", connection_state = "established,related,untracked" },
      { action = "drop", comment = "in: invalid", connection_state = "invalid" },
      { action = "accept", comment = "in: ping", protocol = "icmp" },

      # who can manage the router
      { action = "accept", comment = "in: management port", in_interface = local.mgmt },
      { action = "accept", comment = "in: home (admin)", in_interface = "vlan-home" },
    ],
    flatten([for v in local.restricted : [
      { action = "accept", comment = "in: ${v} DNS + DHCP", in_interface = "vlan-${v}", protocol = "udp", dst_port = "53,67" },
      { action = "accept", comment = "in: ${v} DNS tcp", in_interface = "vlan-${v}", protocol = "tcp", dst_port = "53" },
    ]]),
    [{ action = "drop", comment = "in: drop the rest" }],
  )

  # traffic between networks, and to the internet
  forward_rules = concat(
    [
      # known connections skip the rest of the firewall, much lighter on the CPU
      { action = "fasttrack-connection", comment = "fwd: fasttrack", connection_state = "established,related" },
      { action = "accept", comment = "fwd: replies", connection_state = "established,related,untracked" },
      { action = "drop", comment = "fwd: invalid", connection_state = "invalid" },

      # home reaches everything
      { action = "accept", comment = "fwd: home to everything", in_interface = "vlan-home" },

      # exceptions between networks: add new ones here
      { action = "accept", comment = "fwd: bambuddy to printer", src_address = local.leases.bambuddy.ip, dst_address = local.leases.printer.ip },
      { action = "accept", comment = "fwd: direct Tailscale between prod, dev and dmz", src_address = "10.10.0.0/19", dst_address = "10.10.0.0/19", protocol = "udp", dst_port = "41641" },
    ],
    [for v in local.restricted :
      { action = "accept", comment = "fwd: ${v} to internet", in_interface = "vlan-${v}", out_interface = local.wan }
    ],
    [{ action = "drop", comment = "fwd: drop the rest" }],
  )
}
