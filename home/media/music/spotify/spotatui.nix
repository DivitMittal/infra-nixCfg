{
  inputs,
  hostPlatform,
  ...
}: {
  programs.spotatui = {
    # Neither spotatui's flake nor nixpkgs supports x86_64-darwin (L1), and
    # the flake's cargo build fails against current nixpkgs on Linux too, so
    # it is off everywhere until upstream builds again.
    enable = false;
    package = inputs.spotatui.packages.${hostPlatform.system}.default;
    settings = {
      enable_global_song_count = false;
      behavior = {
        enable_discord_rpc = false;
        enable_announcements = false;
      };
    };
  };
}
