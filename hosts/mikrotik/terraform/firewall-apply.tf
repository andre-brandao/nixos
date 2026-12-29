# Puts the rules from firewall.tf on the router, in order. Nothing to edit here.
locals {
  rules = concat(
    [for r in local.input_rules : merge(r, { chain = "input" })],
    [for r in local.forward_rules : merge(r, { chain = "forward" })],
  )
}

# Terraform creates rules in no fixed order. The two "drop the rest" rules must
# come last, or they would cut off the management port halfway through an apply.
# Rules are keyed by comment, so adding one never touches the others.
resource "routeros_ip_firewall_filter" "rule" {
  for_each         = { for r in local.rules : r.comment => r if !endswith(r.comment, "drop the rest") }
  chain            = each.value.chain
  action           = each.value.action
  comment          = each.value.comment
  connection_state = try(each.value.connection_state, null)
  protocol         = try(each.value.protocol, null)
  dst_port         = try(each.value.dst_port, null)
  src_address      = try(each.value.src_address, null)
  dst_address      = try(each.value.dst_address, null)
  in_interface     = try(each.value.in_interface, null)
  out_interface    = try(each.value.out_interface, null)
  depends_on       = [routeros_interface_vlan.vlan]
}

resource "routeros_ip_firewall_filter" "drop_rest" {
  for_each   = { for r in local.rules : r.comment => r if endswith(r.comment, "drop the rest") }
  chain      = each.value.chain
  action     = each.value.action
  comment    = each.value.comment
  depends_on = [routeros_ip_firewall_filter.rule]
}

# puts the rules in the order of the lists above
resource "routeros_move_items" "rules" {
  resource_path = "/ip/firewall/filter"
  sequence = [for r in local.rules :
    merge(routeros_ip_firewall_filter.rule, routeros_ip_firewall_filter.drop_rest)[r.comment].id
  ]
}

# The rules above only cover IPv4. IPv6 stays off until it has its own rules.
resource "routeros_ipv6_settings" "off" {
  disable_ipv6 = true
  forward      = false
}
