{
  inputs,
  hostPlatform,
  ...
}: {
  programs.spotatui = {
    # Neither spotatui's flake nor nixpkgs supports x86_64-darwin (L1)
    enable = hostPlatform.system != "x86_64-darwin";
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
