# rex — shared multi-user dev box running a shared Rex server.
#
# Self-contained on purpose: imports nothing from modules/ or settings.nix so
# this directory can be lifted out of the repo. The only coupling is flake.nix
# (the `rex` input and pve host auto-discovery).
#
# Deploy:  nixos-rebuild switch --flake .#pve-rex --target-host andre@rex --sudo
# Attach:  rex -S ssh://andre@rex
{
  inputs,
  lib,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
    (modulesPath + "/profiles/qemu-guest.nix")
    inputs.rex.nixosModules.default
    ./modules/users.nix
    ./modules/disko.nix
    ./modules/ai.nix
    ./modules/browser.nix
    ./modules/rexback.nix
  ];

  networking.hostName = "rex";
  time.timeZone = "America/Sao_Paulo";
  i18n.defaultLocale = "en_US.UTF-8";

  # ---- Users ---------------------------------------------------------------
  custom.users = rec {
    andre = {
      admin = true;
      groups = [ "docker" ];
      shell = "zsh";
      tailscale = [ "andre-brandao@github" ];
      sshKeys = [
        "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQCuQkJ02xZKVFiulDUVgtyOzR01L9aj0ydfivlJtuip81NqsfPhwWW4XyW6uLkkhmOsDUsr9ZhEzl4XsLRX2r8PZS03/XBLH/7Yft6P01ECxyCe9vnXZ8i8J3FJ141ZLQPXtNTqpRmPdPYbclDQASqnVu5UKfaBlWyheXni9R0bvPC1FqpozUh4+UVUMJT4dUkThSX+Ph5/czJAZkwzwsKrOn0A99qwX1wmFewh3UJ4QOpYgjE8QTyVdEUnDFdiB2vybrRjWD9kqROQslVG2CtYU+P2aDvLJa2Rdau/mTOyWM+Vn9a/dM55tDuwwD/VJWw97/f2f0YYXs+29OhTZXPKLRLGTURhQgOK6afX6x7EUsPJp+7n2D38FSqskgh4RxU7nf+Ja7YLsqaJCNdLj9yfvOBvBZdHpsf7yykSX9Fdkl9Dqrgg9e6HRmWK4cEULq5JObWyKnizHJEMXCJeGTWO3Z3hxh6fw6c84a6AD2PvckPxpUZpza2grNez+EonBuq0YKgARhv9ZpqOVoKJ6W9Xg7PYZRAOMsAgWFasLZQxgJtne7U4d/Tlp6xWeDr9DbTdqFTm+tsQEYynOb3EG3BsAdTrRunx5xrYPmtk4FYTC+ru6zBpq9yGwafhjwjd1G2YR3z6MToOUykC/veLi9L0uJKeHtw12qaEzs3ETn382Q== root@pve"
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMieINuQUpTfgeZpfUYTpSO27FNJ/rMq08uxGKjW5Mv0 andre-brandao@github/98560022"
      ];
    };
    breno = {
      admin = true;
      groups = [ "docker" ];
      tailscale = [ "oliveira.brenobrandao@gmail.com" ];
      sshKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILA+W8phzDb52WGDE02Y42PAd/NG7WHmyPfmzOlEqpms brenoca35@gmail.com"
      ];
    };
    # Shared pairing account: the `dev` account in the Rex client, rexback
    # (Backstage) sessions, and SSH (ssh dev@rex) with andre's keys. Has sudo
    # so shared sessions can admin the box.
    dev = {
      admin = true;
      shared = true;
      sshKeys = andre.sshKeys;
      tailscale = [
        "andre-brandao@github"
        "oliveira.brenobrandao@gmail.com"
      ];
    };
  };

  # ---- Rex (login server) --------------------------------------------------
  # A root process identifies each caller through the host's tailscaled and
  # runs a Rex server per OS account, as that account. Who may use which
  # account (and each person's default) comes from custom.users.*.tailscale
  # — see modules/users.nix. Pair by choosing the shared `dev` account.
  #
  # Exposed via Tailscale Serve on tailnet HTTPS port 7297 (needs HTTPS
  # certificates enabled for the tailnet).
  #   Attach: rex --server rex.<tailnet>.ts.net
  #   Debug:  journalctl -u rex-login-server -u rex-tailscale-serve
  # Bumping the `rex` flake input restarts servers — do it deliberately.
  services.rex.loginServer = {
    enable = true;
    socketActivation = true;
    tailscaleServe.enable = true;
  };

  # Second, shared server for browser clients (the login server can't allow
  # extra WebSocket origins). Runs as `dev`; Backstage connects to
  # https://rex.<tailnet>.ts.net:7298 — see modules/rexback.nix.
  custom.rexback = {
    enable = true;
    origins = [ "https://backstage.developing.company" ];
  };

  # ---- Boot / VM -----------------------------------------------------------
  boot.loader.grub = {
    enable = true;
    device = "nodev";
    efiSupport = true;
    efiInstallAsRemovable = true;
  };
  boot.loader.efi.canTouchEfiVariables = false;
  services.qemuGuest.enable = true;

  # Docker; members of the `docker` group (andre, breno) can use it — root-equivalent.
  virtualisation.docker = {
    enable = true;
    autoPrune = {
      enable = true;
      dates = "weekly";
    };
  };
  zramSwap = {
    enable = true;
    memoryPercent = 50;
  };

  # ---- Network / access ----------------------------------------------------
  networking.useDHCP = lib.mkDefault true;
  networking.firewall.enable = true;
  services.tailscale.enable = true; # run `sudo tailscale up` once after install
  services.openssh = {
    enable = true;
    openFirewall = true; # LAN + tailnet
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # ---- Nix -----------------------------------------------------------------
  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
    };
    registry.nixpkgs.flake = inputs.nixpkgs;
    nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  # ---- Tooling (projects bring their own toolchains via direnv) ------------
  # direnv + nix-direnv (cached `use flake` shells, GC-rooted). Run
  # `direnv allow` once per repo; after that the devShell loads on `cd`.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    settings.global = {
      hide_env_diff = true; # skip the huge "export +AR +CC ..." line
      warn_timeout = "60s"; # flake builds are slow; don't nag
    };
  };
  programs.git.enable = true;
  environment.systemPackages = with pkgs; [
    ghostty.terminfo # clients SSH in from Ghostty (TERM=xterm-ghostty)

    gh
    helix
    vim
    ripgrep
    fd
    jq
    curl
    htop
    btop
    tmux
  ];

  system.stateVersion = "26.05";
}
