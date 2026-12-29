# Internet side: address from the modem, NAT for everything going out.
resource "routeros_ip_dhcp_client" "wan" {
  interface    = local.wan
  use_peer_dns = false
}

resource "routeros_ip_firewall_nat" "masquerade" {
  chain         = "srcnat"
  action        = "masquerade"
  out_interface = local.wan
}
