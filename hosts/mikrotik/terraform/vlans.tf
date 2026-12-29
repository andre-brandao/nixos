# Bridge and one VLAN per network. Each port is one network (untagged); Proxmox's
# port also carries dev, dmz and home (tagged).
resource "routeros_interface_bridge" "br" {
  name           = "bridge"
  vlan_filtering = true
}

resource "routeros_interface_bridge_port" "port" {
  for_each  = local.ports
  bridge    = routeros_interface_bridge.br.name
  interface = each.key
  pvid      = local.vlans[each.value.vlan].id
}

resource "routeros_interface_bridge_vlan" "vlan" {
  for_each = local.vlans
  bridge   = routeros_interface_bridge.br.name
  vlan_ids = [each.value.id]
  tagged   = concat([routeros_interface_bridge.br.name], [for p, c in local.ports : p if contains(c.tagged, each.key)])
  untagged = [for p, c in local.ports : p if c.vlan == each.key]
}

resource "routeros_interface_vlan" "vlan" {
  for_each  = local.vlans
  name      = "vlan-${each.key}"
  interface = routeros_interface_bridge.br.name
  vlan_id   = each.value.id
}
