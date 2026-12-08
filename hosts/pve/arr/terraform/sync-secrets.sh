#!/usr/bin/env bash
# Write terraform-created values (secrets.tf `sops_secrets`) into
# hosts/pve/arr/secrets.yaml (sops). Values go through stdin, never argv/stdout.
#
# Run by terraform_data.sync_secrets, which passes them as SOPS_SECRETS_JSON.
# By hand, after an apply, it reads `tofu output -json sops_secrets`:
#   ./sync-secrets.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

secrets="$(git rev-parse --show-toplevel)/hosts/pve/arr/secrets.yaml"
tf="$(command -v tofu || command -v terraform)"

json="${SOPS_SECRETS_JSON:-$("$tf" output -json sops_secrets)}"

for key in $(jq -r 'keys[]' <<<"$json"); do
  # sops wants a JSON value on stdin
  jq --arg k "$key" '.[$k]' <<<"$json" |
    sops set --value-stdin --idempotent "$secrets" "[\"$key\"]"
  echo "set $key"
done
