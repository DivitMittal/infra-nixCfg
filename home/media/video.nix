{
  lib,
  pkgs,
  ...
}: {
  home.packages = lib.attrsets.attrValues {
    inherit (pkgs) ffmpeg;
    # yt-dlp-ejs pnpm bundling is broken in nixpkgs-unstable as of 2026-06-09;
    # on Intel Darwin, 26.05 lags upstream releases so run via uvx instead.
    yt-dlp =
      if pkgs.stdenv.hostPlatform.system == "x86_64-darwin"
      then lib.custom.mkUvxBin "yt-dlp" "yt-dlp"
      else pkgs.stable.yt-dlp;
  };
}
