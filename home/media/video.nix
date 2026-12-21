{
  config,
  lib,
  pkgs,
  ...
}: let
  deferCli = config.infra.lazyPackages.cli;
in {
  home.packages = lib.attrsets.attrValues {
    inherit (pkgs) ffmpeg;
    # yt-dlp-ejs pnpm bundling is broken in nixpkgs-unstable as of 2026-06-09;
    # when deferred, run rolling upstream via uvx (see home/media/README.md).
    yt-dlp =
      if deferCli
      then lib.custom.mkUvxBin "yt-dlp" "--refresh yt-dlp"
      else pkgs.stable.yt-dlp;
  };
}
