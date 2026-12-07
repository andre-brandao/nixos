# Secrets decrypt with this VM's own SSH host key (its age recipient is added
# to .sops.yaml by scripts/pve-host-key.sh, which terraform runs before install).
{ ... }:
{
  sops.defaultSopsFile = ../secrets.yaml;
  sops.defaultSopsFormat = "yaml";
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
}
