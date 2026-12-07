# Rex over SSH on every pve VM: no login server, no Tailscale Serve.
# The client starts the remote `rex` itself over your existing SSH access
# (admin.nix keys, tailnet hostnames):
#
#   rex -S ssh://andre@<vm>          e.g. rex -S ssh://andre@arrflix
#
# Only the binary and its xterm-rex terminfo are needed on the VM. The `rex`
# input is pinned in flake.lock; `nix flake update rex` updates every VM.
{ inputs, pkgs, ... }:
{
  environment.systemPackages = [
    inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
