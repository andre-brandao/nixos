# Router address, DHCP server and reservations for every network, plus DNS.
resource "routeros_ip_address" "vlan" {
  for_each  = local.vlans
  address   = "${each.value.net}.1/24"
  interface = routeros_interface_vlan.vlan[each.key].name
}

resource "routeros_ip_pool" "vlan" {
  for_each = local.vlans
  name     = each.key
  ranges   = ["${each.value.net}.${each.value.pool[0]}-${each.value.net}.${each.value.pool[1]}"]
}

resource "routeros_ip_dhcp_server" "vlan" {
  for_each     = local.vlans
  name         = each.key
  interface    = routeros_interface_vlan.vlan[each.key].name
  address_pool = routeros_ip_pool.vlan[each.key].name
  # the router default, written out so every plan does not show it as a change
  dynamic_lease_identifiers = "client-mac,client-id"
}

resource "routeros_ip_dhcp_server_network" "vlan" {
  for_each   = local.vlans
  address    = "${each.value.net}.0/24"
  gateway    = "${each.value.net}.1"
  dns_server = ["${each.value.net}.1"]
}

resource "routeros_ip_dhcp_server_lease" "static" {
  for_each    = local.leases
  server      = routeros_ip_dhcp_server.vlan[each.value.vlan].name
  mac_address = each.value.mac
  address     = each.value.ip
  comment     = each.key
}

resource "routeros_ip_dns" "dns" {
  allow_remote_requests = true
  servers               = ["1.1.1.1", "1.0.0.1"]
}
