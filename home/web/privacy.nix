{
  config,
  pkgs,
  lib,
  hostPlatform,
  ...
}: let
  deferBrowsers = config.infra.lazyPackages.browsers;

  # brew-api's cask snapshot lags Homebrew, and both browsers' CDNs drop old
  # DMGs as soon as a new release lands. Pin the release and include an
  # archive mirror so fetches survive CDN pruning; the fixed sha256 guards both.
  pinCask = cask: version: urls: sha256:
    cask.overrideAttrs (_: {
      inherit version;
      src = pkgs.fetchurl {inherit urls sha256;};
    });
  # Mullvad Browser is unused for now.
  # mullvadBrowser =
  #   pinCask pkgs.brewCasks.mullvad-browser "16.0.4"
  #   [
  #     "https://github.com/mullvad/mullvad-browser/releases/download/16.0.4/mullvad-browser-macos-16.0.4.dmg"
  #     "https://cdn.mullvad.net/browser/16.0.4/mullvad-browser-macos-16.0.4.dmg"
  #   ]
  #   "1134f4f0ee5054a92355414014d07f662d45cca9c3e676a9219ea219dd038a08";
  torBrowser =
    pinCask pkgs.brewCasks.tor-browser "16.0.4"
    [
      "https://archive.torproject.org/tor-package-archive/torbrowser/16.0.4/tor-browser-macos-16.0.4.dmg"
      "https://www.torproject.org/dist/torbrowser/16.0.4/tor-browser-macos-16.0.4.dmg"
    ]
    "9c545d60f154ee33f84d293edb026af053a1ed4ef74a5d6a3d5f0b7e479c7ca1";
in {
  home.packages =
    lib.optionals hostPlatform.isDarwin (
      if deferBrowsers
      then [
        # (lib.custom.mkDeferredDarwinApp pkgs {
        #   package = mullvadBrowser;
        #   appName = "Mullvad Browser";
        # })
        (lib.custom.mkDeferredDarwinApp pkgs {
          package = torBrowser;
          appName = "Tor Browser";
        })
      ]
      else [
        # mullvadBrowser
        torBrowser
      ]
    )
    ++ lib.optionals (!deferBrowsers && hostPlatform.system == "x86_64-linux") [
      # pkgs.mullvad-browser
      pkgs.tor-browser
    ]
    ++ lib.optionals (!deferBrowsers && hostPlatform.system == "i686-linux") [
      pkgs.tor-browser
    ];

  programs.deferredApps.extraApps = lib.mkIf (hostPlatform.isLinux && deferBrowsers) (
    lib.optionalAttrs (hostPlatform.system == "x86_64-linux") {
      # mullvad-browser = {
      #   package = pkgs.mullvad-browser;
      #   categories = ["Network" "WebBrowser"];
      # };
      tor-browser = {
        package = pkgs.tor-browser;
        categories = ["Network" "WebBrowser"];
      };
    }
    // lib.optionalAttrs (hostPlatform.system == "i686-linux") {
      tor-browser = {
        package = pkgs.tor-browser;
        categories = ["Network" "WebBrowser"];
      };
    }
  );
}
