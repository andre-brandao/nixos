#!/usr/bin/env bash
# Give a pve VM its own SSH host key and make it a sops recipient for that
# host's secrets, so sops-nix decrypts with /etc/ssh/ssh_host_ed25519_key and
# no personal age key has to be copied onto the VM.
#
#   scripts/pve-host-key.sh <host>
#       1. creates ~/.local/share/pve-host-keys/<host>/etc/ssh/ssh_host_ed25519_key
#          (once; kept outside the repo; back it up or regenerate + rerun)
#       2. derives its age recipient (ssh-to-age)
#       3. adds/updates the `# host:<host>` rule in .sops.yaml
#       4. re-encrypts hosts/pve/<host>/secrets.yaml (sops updatekeys)
#       Prints {"host": ..., "age": ...} on stdout (terraform data "external").
#       Idempotent: safe to run on every terraform plan.
#
#   PVE_HOST=<host> PVE_HOST_KEY_MODE=extra-files scripts/pve-host-key.sh
#       Copies the key tree into the current directory. This is the
#       nixos-anywhere `extra_files_script` mode (files land in the target's /).
#
# For an already-installed VM, read its existing key instead of generating one:
#   mkdir -p ~/.local/share/pve-host-keys/<host>/etc/ssh
#   ssh andre@<host> sudo cat /etc/ssh/ssh_host_ed25519_key > ~/.local/share/pve-host-keys/<host>/etc/ssh/ssh_host_ed25519_key
#   chmod 600 ...; scripts/pve-host-key.sh <host>
set -euo pipefail

log() { echo "pve-host-key: $*" >&2; }

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
store="${PVE_HOST_KEYS_DIR:-$HOME/.local/share/pve-host-keys}"

if [[ "${PVE_HOST_KEY_MODE:-}" == "extra-files" ]]; then
  host="${PVE_HOST:?PVE_HOST must be set}"
  src="$store/$host"
  [[ -f "$src/etc/ssh/ssh_host_ed25519_key" ]] || { log "no key for $host in $src"; exit 1; }
  cp -a "$src/." .
  chmod 600 etc/ssh/ssh_host_ed25519_key
  log "copied host key for $host"
  exit 0
fi

host="${1:?usage: pve-host-key.sh <host>}"
[[ "$host" =~ ^[a-z0-9-]+$ ]] || { log "bad host name: $host"; exit 1; }

# tools: prefer PATH, fall back to nixpkgs
run() {
  if command -v "$1" >/dev/null; then "$@"; else nix run "nixpkgs#$1" -- "${@:2}"; fi
}

keydir="$store/$host/etc/ssh"
key="$keydir/ssh_host_ed25519_key"
if [[ ! -f "$key" ]]; then
  mkdir -p "$keydir"
  chmod 700 "$store" "$store/$host" 2>/dev/null || true
  ssh-keygen -q -t ed25519 -N "" -C "root@$host" -f "$key" >&2
  log "generated $key"
fi
age="$(run ssh-to-age < "$key.pub")"

# .sops.yaml: one fixed-shape rule per host, kept above the catch-all marker
sops_cfg="$repo/.sops.yaml"
marker="  # end-hosts"
grep -qF "$marker" "$sops_cfg" || { log "marker '$marker' missing in .sops.yaml"; exit 1; }
if grep -qF "          - $age # host:$host" "$sops_cfg"; then
  changed=0
else
  tmp="$(mktemp)"
  awk -v host="$host" -v age="$age" -v marker="$marker" '
    $0 == "  # host:" host { skip = 6 }          # drop an old rule for this host
    skip > 0 { skip--; next }
    $0 == marker {
      print "  # host:" host
      print "  - path_regex: hosts/pve/" host "/secrets\\.yaml$"
      print "    key_groups:"
      print "      - age:"
      print "          - *primary"
      print "          - " age " # host:" host
    }
    { print }
  ' "$sops_cfg" > "$tmp"
  mv "$tmp" "$sops_cfg"
  changed=1
  log "set .sops.yaml rule for $host -> $age"
fi

secrets="$repo/hosts/pve/$host/secrets.yaml"
if [[ -f "$secrets" && $changed == 1 ]]; then
  (cd "$repo" && run sops updatekeys --yes "hosts/pve/$host/secrets.yaml" >&2)
  log "re-encrypted hosts/pve/$host/secrets.yaml"
fi

printf '{"host":"%s","age":"%s"}\n' "$host" "$age"
