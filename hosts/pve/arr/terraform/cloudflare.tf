# cinelist.net on the Hobby Cloudflare account, for the arr VM:
#   - tunnel `arr` (remotely managed): one catch-all rule -> traefik
#   - one proxied CNAME per name in ../public-hosts.json -> the tunnel
#   - a scoped DNS-edit token for traefik's cloudflare DNS-01 certificates
#   - a read-only tunnel-status token for the homepage cloudflared widget
#
# Tokens reach ../secrets.yaml through secrets.tf.
#
# The zone itself is added in the dashboard (it already exists, so it is read
# here, not managed).

locals {
  domain = "cinelist.net"

  # Public hostnames: shared with traefik (hosts/pve/arr/modules/traefik.nix),
  # which routes each to its port. One entry there = one CNAME here.
  public = keys(jsondecode(file("${path.module}/../public-hosts.json")))

  # The tunnel sends whatever reaches it to traefik's external entrypoint
  # (:444) on arr; traefik does the per-hostname routing.
  origin = "https://localhost:444"
}

data "cloudflare_zone" "this" {
  filter = { name = local.domain }
}

locals {
  zone_id    = data.cloudflare_zone.this.zone_id
  account_id = data.cloudflare_zone.this.account.id
}

# ---- Tunnel ----------------------------------------------------------------

resource "cloudflare_zero_trust_tunnel_cloudflared" "arr" {
  account_id = local.account_id
  name       = "arr"
  config_src = "cloudflare"
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "arr" {
  account_id = local.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.arr.id

  config = {
    ingress = [{
      service = local.origin
      origin_request = {
        # TLS SNI = the requested hostname, so traefik's wildcard cert
        # verifies and its Host() routers match.
        match_sn_ito_host = true
      }
    }]
  }
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "arr" {
  account_id = local.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.arr.id
}

# One explicit CNAME per public hostname -> the tunnel.
resource "cloudflare_dns_record" "public" {
  for_each = toset(local.public)

  zone_id = local.zone_id
  name    = "${each.value}.${local.domain}"
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.arr.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "-> arr tunnel -> traefik (terraform)"
}

# ---- DNS token for traefik (lego cloudflare DNS-01) ------------------------

data "cloudflare_account_api_token_permission_groups_list" "dns_write" {
  account_id = local.account_id
  name       = "DNS Write"
  scope      = "com.cloudflare.api.account.zone"
}

data "cloudflare_account_api_token_permission_groups_list" "zone_read" {
  account_id = local.account_id
  name       = "Zone Read"
  scope      = "com.cloudflare.api.account.zone"
}

resource "cloudflare_account_token" "traefik" {
  account_id = local.account_id
  name       = "arr traefik dns-01 (${local.domain})"

  policies = [{
    effect = "allow"
    permission_groups = [
      { id = data.cloudflare_account_api_token_permission_groups_list.dns_write.result[0].id },
      { id = data.cloudflare_account_api_token_permission_groups_list.zone_read.result[0].id },
    ]
    resources = jsonencode({
      "com.cloudflare.api.account.zone.${local.zone_id}" = "*"
    })
  }]
}

# ---- Read-only token for the homepage cloudflared widget -------------------

data "cloudflare_account_api_token_permission_groups_list" "tunnel_read" {
  account_id = local.account_id
  name       = "Cloudflare Tunnel Read"
  scope      = "com.cloudflare.api.account"
}

resource "cloudflare_account_token" "homepage" {
  account_id = local.account_id
  name       = "arr homepage tunnel status (read-only)"

  policies = [{
    effect = "allow"
    permission_groups = [
      { id = data.cloudflare_account_api_token_permission_groups_list.tunnel_read.result[0].id },
    ]
    resources = jsonencode({
      "com.cloudflare.api.account.${local.account_id}" = "*"
    })
  }]
}

# ---- Outputs ---------------------------------------------------------------

output "tunnel_id" {
  value = cloudflare_zero_trust_tunnel_cloudflared.arr.id
}

output "nameservers" {
  description = "Set these at the registrar to activate the zone on this account."
  value       = data.cloudflare_zone.this.name_servers
}
