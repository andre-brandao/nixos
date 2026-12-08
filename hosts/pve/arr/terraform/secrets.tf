# Values terraform creates that arr needs at runtime, written into
# ../secrets.yaml (sops) by sync-secrets.sh whenever any of them changes.
# Add a secret: one line in `sops_secrets` (key = sops key name).
#
# The system build runs at plan time, before these exist, so after a change
# apply twice:
#   tofu apply -target=terraform_data.sync_secrets   # create + write secrets.yaml
#   tofu apply                                       # build + deploy arr with them

locals {
  sops_secrets = {
    # cloudflared (tunnel) + traefik (DNS-01)
    cf_tunnel_token = data.cloudflare_zero_trust_tunnel_cloudflared_token.arr.token
    cf_api_token    = cloudflare_account_token.traefik.value
    # homepage widgets
    cf_homepage_token = cloudflare_account_token.homepage.value
    cf_account_id     = local.account_id
    cf_tunnel_id      = cloudflare_zero_trust_tunnel_cloudflared.arr.id
  }
}

resource "terraform_data" "sync_secrets" {
  # re-run when anything changes (a hash, so nothing secret in the plan)
  triggers_replace = [sha256(jsonencode(local.sops_secrets))]

  # Values passed directly: mid-apply, `tofu output` would still read old state.
  provisioner "local-exec" {
    command = "${path.module}/sync-secrets.sh"
    environment = {
      SOPS_SECRETS_JSON = jsonencode(local.sops_secrets)
    }
  }
}

# For running ./sync-secrets.sh by hand.
output "sops_secrets" {
  value     = local.sops_secrets
  sensitive = true
}
