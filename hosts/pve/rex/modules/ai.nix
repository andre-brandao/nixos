# AI coding agents from nixpkgs-unstable (update: nix flake update nixpkgs-unstable)
#
#   claude — each person signs in with their own Claude account (`claude`, then /login).
#   codex  — stock codex. Run `setup-codex` once per user to point it at our
#            LiteLLM gateway with a personal virtual key.
{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  agents = import inputs.nixpkgs-unstable {
    inherit (pkgs.stdenv.hostPlatform) system;
    # claude-code is unfree; allow only it
    config.allowUnfreePredicate = p: lib.getName p == "claude-code";
  };
  gatewayUrl = "https://llm.developing.company/v1";

  setup-codex = pkgs.writeShellScriptBin "setup-codex" ''
    set -euo pipefail
    keyfile="''${XDG_CONFIG_HOME:-$HOME/.config}/llm-gateway/key"
    codex_home="''${CODEX_HOME:-$HOME/.codex}"
    config="$codex_home/config.toml"

    # 1. personal LiteLLM virtual key
    if [ -s "$keyfile" ] && [ "''${1:-}" != "--rekey" ]; then
      echo "gateway key: keeping $keyfile (run 'setup-codex --rekey' to replace)"
    else
      read -rsp "LiteLLM virtual key (sk-...): " key; echo
      [ -n "$key" ] || { echo "no key given" >&2; exit 1; }
      mkdir -p "$(dirname "$keyfile")"
      install -m600 /dev/stdin "$keyfile" <<< "$key"
      echo "gateway key: saved to $keyfile"
    fi

    # 2. codex provider config (only added once; your other settings are kept)
    mkdir -p "$codex_home"
    touch "$config"
    if grep -q '^\[model_providers\.gateway\]' "$config"; then
      echo "codex config: gateway provider already in $config"
    else
      tmp="$(mktemp)"
      if grep -q '^model_provider *=' "$config"; then
        echo "codex config: you already set model_provider; leaving it (set it to \"gateway\" to use the gateway)"
        top=""
      else
        top='model_provider = "gateway"'
      fi
      { [ -n "$top" ] && echo "$top"; cat "$config"; printf '%s\n' \
          "" \
          "[model_providers.gateway]" \
          'name = "LiteLLM gateway"' \
          'base_url = "${gatewayUrl}"' \
          'env_key = "LLM_GATEWAY_API_KEY"' \
          'wire_api = "responses"'
      } > "$tmp"
      mv "$tmp" "$config"
      echo "codex config: gateway provider added to $config"
    fi

    echo "done. open a new shell (or: export LLM_GATEWAY_API_KEY=\"\$(< $keyfile)\") and run codex"
  '';
in
{
  environment.systemPackages = [
    # The wrapper prefixes LD_LIBRARY_PATH with alsa-lib, and every child of a
    # Claude session inherits it. Unstable's alsa-lib needs a newer glibc than
    # the system, which broke system Chromium ("GLIBC_2.43 not found"). Use the
    # system alsa-lib (older glibc, so still loadable by claude itself).
    (agents.claude-code.override { inherit (pkgs) alsa-lib; })
    agents.codex
    setup-codex
  ];

  # Export each user's gateway key (written by setup-codex) for codex's env_key.
  environment.interactiveShellInit = ''
    if [ -z "''${LLM_GATEWAY_API_KEY:-}" ] && [ -r "''${XDG_CONFIG_HOME:-$HOME/.config}/llm-gateway/key" ]; then
      LLM_GATEWAY_API_KEY="$(< "''${XDG_CONFIG_HOME:-$HOME/.config}/llm-gateway/key")"
      export LLM_GATEWAY_API_KEY
    fi
  '';
}
