{
  pkgs,
  lib,
  hostPlatform,
  ...
}: let
  # brew-api's cask snapshot lags Homebrew and still points at 16.0.3, whose
  # DMG Mullvad's CDN no longer serves. Use Homebrew's current release.
  mullvadBrowserDarwin = pkgs.brewCasks.mullvad-browser.overrideAttrs (_: rec {
    version = "16.0.4";
    src = pkgs.fetchurl {
      url = "https://cdn.mullvad.net/browser/${version}/mullvad-browser-macos-${version}.dmg";
      sha256 = "1134f4f0ee5054a92355414014d07f662d45cca9c3e676a9219ea219dd038a08";
    };
  });
in {
  home.packages =
    lib.optionals hostPlatform.isDarwin [
      mullvadBrowserDarwin
      pkgs.brewCasks.tor-browser
    ]
    ++ lib.optionals (hostPlatform.system == "x86_64-linux") [
      pkgs.mullvad-browser
      pkgs.tor-browser
    ]
    ++ lib.optionals (hostPlatform.system == "i686-linux") [
      pkgs.tor-browser
    ];
}
