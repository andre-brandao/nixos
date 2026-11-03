#!/usr/bin/env nix
#!nix shell nixpkgs#bash nixpkgs#curl nixpkgs#gnused nixpkgs#gnugrep nixpkgs#nix nixpkgs#jq -c bash
# shellcheck shell=bash
#
# Moves the block/buzz pin (source.nix) to the newest `desktop-v*` release and
# refreshes the sidecars' cargo hash. Run from anywhere: ./pkgs/buzz-app/update.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." &>/dev/null && pwd)"
source_nix="$SCRIPT_DIR/source.nix"

gh_token="${GITHUB_TOKEN:-}"
api() { curl --fail -sS ${gh_token:+-u ":$gh_token"} "https://api.github.com/repos/block/buzz/$1"; }

tag="$(api "releases?per_page=50" | jq -r '[.[] | select(.draft | not) | .tag_name | select(startswith("desktop-v"))] | first')"
if [[ -z $tag || $tag == "null" ]]; then
  echo "could not determine the latest desktop-v* release" >&2
  exit 1
fi

latest="${tag#desktop-v}"
current="$(sed -n 's/^[[:space:]]*version = "\([^"]*\)";.*/\1/p' "$source_nix" | head -1)"
if [[ $current == "$latest" ]]; then
  echo ":: buzz already at $latest"
  exit 0
fi

ref="$(api "git/ref/tags/$tag")"
rev="$(jq -r '.object.sha' <<<"$ref")"
if [[ $(jq -r '.object.type' <<<"$ref") == "tag" ]]; then
  rev="$(api "git/tags/$rev" | jq -r '.object.sha')"
fi

src_hash="$(nix store prefetch-file --json --unpack --name source \
  "https://github.com/block/buzz/archive/$rev.tar.gz" | jq -r '.hash')"

sed -i \
  -e "s|^\([[:space:]]*\)version = \".*\";|\1version = \"$latest\";|" \
  -e "s|^\([[:space:]]*\)rev = \".*\";|\1rev = \"$rev\";|" \
  -e "s|^\([[:space:]]*\)hash = \".*\";|\1hash = \"$src_hash\";|" \
  "$source_nix"

# Fixed-output rebuild: plant a wrong hash, read the real one off the failure.
set_hash() {
  sed -i "s|^\([[:space:]]*\)$1 = \".*\";|\1$1 = \"$2\";|" "$source_nix"
}

refresh_hash() {
  local name="$1" deps="$2" old log
  old="$(sed -n "s/^[[:space:]]*$name = \"\(.*\)\";.*/\1/p" "$source_nix")"
  set_hash "$name" "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
  log="$(nix build "$REPO_ROOT#$deps" --no-link 2>&1 || true)"
  if ! grep -q "got:" <<<"$log"; then
    set_hash "$name" "$old"
    echo "$deps: failed to fetch" >&2
    exit 1
  fi
  set_hash "$name" "$(grep -oP 'got:\s+\K\S+' <<<"$log" | tail -1)"
}

refresh_hash cargoHash buzz-sidecars.cargoDeps

echo ":: buzz $current -> $latest"
