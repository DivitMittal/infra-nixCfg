{
  config,
  lib,
  pkgs,
  ...
}: let
  deferCli = config.infra.lazyPackages.cli;
  useUvx = deferCli || pkgs.stdenv.hostPlatform.system == "x86_64-darwin";
in {
  home.packages = lib.attrsets.attrValues {
    inherit (pkgs) ffmpeg;
    inherit (pkgs.custom) moviebox-tui;
    # yt-dlp-ejs pnpm bundling is broken in nixpkgs-unstable as of 2026-06-09;
    # when deferred or on Intel Darwin (frozen 26.05), run rolling upstream
    # via uvx (see home/media/README.md).
    yt-dlp =
      if useUvx
      then lib.custom.mkUvxBin "yt-dlp" "--refresh yt-dlp"
      else pkgs.stable.yt-dlp;
  };
}
