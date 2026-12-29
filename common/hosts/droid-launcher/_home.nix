# Toolkits come from the host's `launcher.toolkits` (see launcher.nix).
toolkits: {
  lib,
  pkgs,
  launcherTemplate,
  ...
}: let
  # A Neovim distro compiles treesitter grammars on first launch, so the editor
  # toolkit cannot stand without a compiler.
  wantBuild = toolkits.build || toolkits.editor;

  # Shared tty modules from the rest of the flake. Only ones that need nothing
  # beyond pkgs/config are pulled in: the droid class doesn't load common/home, and
  # launcher.nix hands home-manager only `self` and `hostPlatform`.
  homeTty = ../../../home/tty;
  sharedShellModules = [
    (homeTty + "/shells/fish.nix")
    (homeTty + "/shells/prompt.nix")
    (homeTty + "/find/fzf.nix")
    (homeTty + "/atuin.nix")
  ];
  # Animated ASCII logo beside whatever the fastfetch config below prints.
  sharedEyeCandyModules = [(homeTty + "/ascii/fetch.nix")];

  basePackages = with pkgs; [ncurses];
  shellPackages = with pkgs; [eza zoxide yazi fd ripgrep];
  eyeCandyPackages = with pkgs; [fastfetch timg chafa];
  editorPackages = with pkgs; [neovim tree-sitter lazygit python3 imagemagick];
  buildPackages = with pkgs; [gcc gnumake cmake pkg-config binutils autoconf automake libtool patch gettext file unzip gnutar gzip xz];
  nodePackages = with pkgs; [nodejs];
  goPackages = with pkgs; [go];
  pythonPackages = with pkgs; [python3 uv];
  # Pick apps that can draw in software: there is no OpenGL driver here (nixpkgs looks for
  # one in /run/opengl-driver), and an app that insists on one, like imv, aborts on start.
  # xterm is deliberately absent too: it dies on setuid() under Android.
  guiPackages = with pkgs; [
    xkeyboard-config # both displays need its keymaps; X11 doesn't start without them
    openbox # X11 Display only: started with it, maximizes its windows
    dejavu_fonts # boxes instead of text otherwise
    swayimg # `swayimg plot.png` opens a window from any shell
  ];
  # What the drawer entry opens. swayimg exits if it finds no image, so it gets folders
  # that have some. Arguments replace them: `gallery ~/plots`.
  gallery = pkgs.writeShellScriptBin "gallery" ''
    if [ $# -eq 0 ]; then
      set -- "$HOME/Pictures"
      [ ! -d "$HOME/storage/pictures" ] || set -- "$@" "$HOME/storage/pictures"
    fi
    exec ${pkgs.swayimg}/bin/swayimg --gallery --execute 'swayimg.imagelist.recursive = true' "$@"
  '';

  # `setup-nvim`: AstroNvim/NvChad/LazyVim/kickstart chooser with OSC 52 clipboard,
  # phone-width wrap, and a colourscheme generated from the wallpaper palette.
  nvimTools = import "${launcherTemplate}/nvim-tools.nix" {inherit pkgs;};
in {
  imports =
    lib.optionals toolkits.shell sharedShellModules
    ++ lib.optionals toolkits.eyeCandy sharedEyeCandyModules;

  home.packages =
    basePackages
    ++ lib.optionals toolkits.shell shellPackages
    ++ lib.optionals toolkits.eyeCandy eyeCandyPackages
    ++ lib.optionals toolkits.editor (editorPackages ++ nvimTools)
    ++ lib.optionals wantBuild buildPackages
    ++ lib.optionals toolkits.node nodePackages
    ++ lib.optionals toolkits.go goPackages
    ++ lib.optionals toolkits.python pythonPackages
    ++ lib.optionals toolkits.gui (guiPackages ++ [gallery]);

  # The drawer lists the profile's .desktop files, but not NoDisplay ones, and image viewers
  # mark theirs NoDisplay. This replaces swayimg's; without it "Linux apps" has only the
  # empty display.
  xdg.desktopEntries = lib.mkIf toolkits.gui {
    swayimg = {
      name = "swayimg";
      genericName = "Image viewer";
      exec = "gallery";
      icon = "swayimg";
      categories = ["Graphics" "Viewer"];
    };
  };

  # Android has no systemd, but Home Manager assumes it on every Linux platform.
  systemd.user.enable = false;

  home.activation.repairLauncherX11 = lib.mkIf toolkits.gui (lib.hm.dag.entryAfter ["writeBoundary"] ''
    $DRY_RUN_CMD ${pkgs.bash}/bin/bash ${./repair-x11.sh} "''${HOME%/*}/usr"
  '');

  programs.fish = lib.mkIf toolkits.shell {
    enable = true;
    # The bits of the template's config.fish the launcher itself relies on.
    shellInit = ''
      # launcherctl and tai live in the proot's /bin, outside the generated PATH.
      # Appended so nix binaries keep priority.
      test -d /nix; and fish_add_path --global --append /bin
      fish_add_path --global "$HOME/.termux/bin"

      set -gx TMPDIR "$HOME/.tmp"
      mkdir -p "$TMPDIR"
      set -q COLORTERM; or set -gx COLORTERM truecolor
    '';
  };

  # Launcher fastfetch config: the logo is an animated GIF drawn over the kitty
  # graphics protocol, which the launcher terminal implements natively. Stock
  # fastfetch shows the first frame; the template's overlays.nix animates it but
  # has to compile on the phone (~20 min), so it isn't applied here.
  xdg.configFile."fastfetch/config.jsonc" = lib.mkIf toolkits.eyeCandy {
    source = "${launcherTemplate}/config/fastfetch/config.jsonc";
  };
  # Copied once to a writable path, so swapping in another GIF needs no switch.
  home.activation.fastfetchLogo = lib.mkIf toolkits.eyeCandy (lib.hm.dag.entryAfter ["writeBoundary"] ''
    if [ ! -e "$HOME/Pictures/gif/skel.gif" ]; then
      $DRY_RUN_CMD mkdir -p "$HOME/Pictures/gif"
      $DRY_RUN_CMD cp ${launcherTemplate}/config/fastfetch/logo.gif "$HOME/Pictures/gif/skel.gif"
      $DRY_RUN_CMD chmod u+w "$HOME/Pictures/gif/skel.gif"
    fi
  '');

  home.sessionVariables =
    {
      EDITOR = "nvim";
      PAGER = "less";
      # Nothing in the bootstrap sets a locale, so glibc falls back to "C" and
      # UTF-8 box-drawing/prompt glyphs misrender everywhere. C.UTF-8 needs no
      # locale archive.
      LANG = "C.UTF-8";
    }
    // lib.optionalAttrs toolkits.node {
      # npm's default prefix is the nix profile, a read-only store path.
      NPM_CONFIG_PREFIX = "$HOME/.npm-global";
    }
    // lib.optionalAttrs toolkits.go {
      GOPATH = "$HOME/go";
      GOBIN = "$HOME/go/bin";
    }
    // lib.optionalAttrs toolkits.python {
      # uv's own python-build-standalone downloads expect a distro loader
      # (/lib/ld-linux-aarch64.so.1) that doesn't exist inside the proot;
      # point uv at the nix python3 instead.
      UV_PYTHON_DOWNLOADS = "never";
      UV_PYTHON_PREFERENCE = "only-system";
    };

  home.sessionPath = [
    "$HOME/.local/bin"
    "$HOME/.npm-global/bin"
    "$HOME/go/bin"
  ];

  # home.stateVersion is set by the shared bridge, common/hosts/droid/home-manager.nix.
}
