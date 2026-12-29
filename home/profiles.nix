{import-tree}: let
  tty = [(import-tree ./tty)];
  dev = import-tree ./dev;
in {
  inherit tty;

  full =
    tty
    ++ [
      ./gui/setup.nix
      dev
      (import-tree ./comms)
      (import-tree ./tools)
      (import-tree ./web)
      (import-tree ./media)
    ];

  ttyDev = tty ++ [dev];

  headless = [
    {fonts.fontconfig.enable = false;}
    ./tty/alt.nix
    ./tty/atuin.nix
    ./tty/btop.nix
    ./tty/help.nix
    ./tty/viewers.nix
    ./tty/editors/editorconfig.nix
    ./tty/editors/misc.nix
    ./tty/editors/vim.nix
    (import-tree ./tty/find)
    ./tty/network/misc.nix
    (import-tree ./tty/pagers)
    (import-tree ./tty/shells)
    (import-tree ./tty/vcs)
    dev
  ];
}
