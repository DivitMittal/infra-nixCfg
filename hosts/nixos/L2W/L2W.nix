# NixOS-WSL inside L2's Windows install. Besides being a Linux shell there, it
# is where nix-win evaluates winConfigurations.l2: nix-win.ps1 runs
# `wsl.exe -d NixOS -u <Windows username>`, so the default user is vanee.
{
  lib,
  pkgs,
  ...
}: {
  imports = [../_wsl.nix];

  wsl.defaultUser = "vanee";

  # L2 has 8 GB of RAM and WSL gets half, so an unbounded Home Manager build
  # is OOM-killed (exit 137). Bound it, and add swap on top of WSL's 1 GB.
  nix.settings = {
    max-jobs = lib.mkForce 2;
    cores = lib.mkForce 3;
  };
  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 12 * 1024;
    }
  ];

  # The Linux side of L2's Windows/WSL split (see common/hosts/win/packages.nix):
  # language toolchains and CLI/TUI tools, which were previously scoop installs
  # on Windows.
  environment.systemPackages = with pkgs; [
    # Toolchains
    nodejs
    bun
    uv
    python3
    rustup

    # CLI and TUI tools
    ripgrep
    fd
    fzf
    jq
    lazygit
    yazi
    zoxide
    neovim
    gh
    croc
    ouch
    ffmpeg

    # Coding agents
    claude-code
    codex
  ];

  # The distro was imported from the NixOS-WSL 26.05 tarball.
  system.stateVersion = "26.05";
}
