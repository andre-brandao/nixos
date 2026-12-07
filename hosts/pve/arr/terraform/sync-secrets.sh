#!/usr/bin/env bash
# Put the Cloudflare tunnel token and traefik DNS token into
# hosts/pve/arr/secrets.yaml (sops). Values go through stdin, never argv/stdout.
#
# Run by terraform_data.sync_secrets (cloudflare.tf), which passes the values
# as CF_TUNNEL_TOKEN / CF_API_TOKEN. By hand, after an apply, it reads them
# from `tofu output` instead:   ./sync-secrets.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

secrets="$(git rev-parse --show-toplevel)/hosts/pve/arr/secrets.yaml"
tf="$(command -v tofu || command -v terraform)"

put() { # <sops key> <env var> <terraform output>
  if [[ -n "${!2:-}" ]]; then printf '%s' "${!2}"; else "$tf" output -raw "$3"; fi |
    jq -Rs . | # sops wants a JSON value on stdin
    sops set --value-stdin --idempotent "$secrets" "[\"$1\"]"
  echo "set $1"
}

put cf_tunnel_token CF_TUNNEL_TOKEN tunnel_token
put cf_api_token CF_API_TOKEN dns_api_token
