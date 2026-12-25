{
  self,
  lib,
  pkgs,
  ...
}: {
  # https://github.com/areofyl/fetch: the animated ASCII logo, and the default
  # greeting. fastfetch (./fastfetch.nix) keeps the image logo. Also imported by
  # common/hosts/droid-launcher, so it takes nothing beyond pkgs, lib and self.
  #
  # Installed from overlays/custom.nix rather than through upstream's
  # home-manager module, which can't take a patched package.
  home.packages = [pkgs.areofyl-fetch];

  xdg.configFile."fetch/config".text = ''
    # Info lines are fastfetch's own output, re-read every 5 s while spinning.
    # Change them in the fastfetch config, not here.
    fastfetch=5

    # Only used when fastfetch fails to run.
    os
    kernel
    terminal
    cpu
    gpu
    memory
    swap
    ip
    label_color=magenta

    light=top-left
    spin=xy
    depth=2.0
    logo_outer=magenta
    logo_inner=white
  '';

  # Any key ends it and reaches the prompt; --duration stops an unattended one.
  # The checks keep it out of scripts, editors probing a login shell, and panes.
  programs.fish.loginShellInit = lib.mkAfter ''
    if status is-interactive; and isatty stdin; and isatty stdout
        and test "$TERM" != dumb; and not set -q TMUX; and not set -q ZELLIJ
        fetch --duration 15
    end
  '';

  # ASCII rendition of assets/qezta.png (fastfetch's logo). Glyphs follow
  # fetch's own relief weights so the torus spins with real depth; regenerate:
  #   nix shell nixpkgs#python3Packages.pillow -c \
  #     python3 utils/qezta_fetch_logo.py assets/qezta.png > assets/qezta-fetch-logo.txt
  xdg.configFile."fetch/logo.txt".source = self + "/assets/qezta-fetch-logo.txt";
}
