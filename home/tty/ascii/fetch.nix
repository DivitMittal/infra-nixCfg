{pkgs, ...}: let
  logo = "${pkgs.custom.qezta-ascii}/fetch";
in {
  # https://github.com/areofyl/fetch: the animated ASCII logo, and the default
  # greeting. fastfetch (./fastfetch.nix) keeps the image logo. Also imported by
  # common/hosts/droid-launcher, so it takes nothing beyond pkgs.
  #
  # Installed from overlays/custom.nix rather than through upstream's
  # home-manager module, which can't take a patched package.
  home.packages = [pkgs.areofyl-fetch];

  xdg.configFile."fetch/config".text = ''
    # Info lines are fastfetch's own output, re-read every 5 s while it plays.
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

    # The logo with moving spikes, 40 x 20 like fastfetch's image, or the
    # largest smaller size that fits beside the info.
    frames=${logo}/40.txt
    frames=${logo}/34.txt
    frames=${logo}/24.txt
    fps=10

    # Only used when none fits, and logo.txt spins instead.
    light=top-left
    spin=xy
    depth=2.0
    logo_outer=magenta
    logo_inner=white
  '';

  # Plays until a key is pressed; the key itself lands in the prompt. fish calls
  # its greeting after config.fish, so the shell behind is ready by then, and
  # direnv is loaded meanwhile (the prompt's own hook then finds it cached).
  # It pauses while the terminal reports that its window is unfocused.
  # The checks keep it out of scripts, editors probing a login shell, and panes.
  programs.fish.functions.fish_greeting = ''
    status is-login; and isatty stdin; and isatty stdout
    and test "$TERM" != dumb; and test "$TERM_PROGRAM" != vscode
    and not set -q TMUX; and not set -q ZELLIJ
    or return

    if type -q direnv
        direnv export fish </dev/null &>/dev/null &
        disown
    end
    fetch
  '';

  # The same logo as a still, in the characters fetch builds its relief from.
  xdg.configFile."fetch/logo.txt".source = "${logo}/logo.txt";
}
