# Community extensions ported from a Raycast export, built from
# github:raycast/extensions source via vicinae's Raycast-compat shim
# (`inputs.vicinae.lib.<system>.mkRayCastExtension`, see ./setup.nix).
#
# `name` is each extension's package.json name (the id vicinae loads it
# under); `folder` is only set when it differs from the raycast/extensions
# checkout path. All pinned to the same upstream monorepo revision.
#
# "screenocr" and "clean-keyboard" compile their own Swift package via `ray
# build`'s swift-files plugin, which resolves SPM dependencies over the
# network and needs Apple's Swift toolchain, so they can't be built from
# source here. screenocr is instead taken prebuilt (universal binary) from
# the Raycast store, see `storeExtensions` below and ./setup.nix.
# clean-keyboard stays excluded.
{
  rev = "4b4da7b2cdf53e61789fb5f7a3ddd92c68e5f8fa";

  # Prebuilt store releases (macOS only). Bump `hash` when the author
  # publishes a new version; the fetch fails on a mismatch.
  storeExtensions = [
    {
      author = "huzef44";
      name = "screenocr";
      hash = "sha256-aQJf7jTtBwopJQofndnCMMC8J5O84zs41V1prrKIBNU=";
    }
  ];

  extensions = [
    {
      name = "stock-tracker";
      hash = "sha256-fQc0bF41VOTiEXIv2G/uA1T/Mjc2WA6PyhgC0QKmv4E=";
    }
    {
      name = "glyph-search";
      hash = "sha256-zHbR5w1nLO288euH+xjVbnBI20HG4rBbGIdT+scgowY=";
    }
    {
      name = "restart-system-processes";
      hash = "sha256-mcgBHhXZrCIkOAX295UJE49h2zpD7KPNMWoM5El0dWo=";
    }
    # {
    #   name = "onenote";
    #   hash = "sha256-6fSeX2Yb5QIksVMM8RvgKZGhjjdafVZ525qsVj89BGc=";
    # }
    {
      name = "port-manager";
      hash = "sha256-JEFRI6228dyuW37OFSeQOe0VU6VhPN/NKgiD5PkXj2k=";
    }
    {
      name = "guitar-chords";
      hash = "sha256-pcftfMRlPSSpLIh0gLcVKD6G665E0ZTsf7OM1GAhdX0=";
    }
    {
      name = "open-with-app";
      hash = "sha256-HavqvJ6y6f/vH/sqBpiDKozavtzEYhyQFKTalyKZg1w=";
    }
    {
      name = "shortcuts-search";
      hash = "sha256-ZUuEgFugQ7j1DZFzwG32K505M5hpnqt7JMbFN4IuzUI=";
    }
    {
      # package.json name is "translate"; raycast/extensions folder is "google-translate"
      name = "translate";
      folder = "google-translate";
      hash = "sha256-YD06Eu7NpPx26EOOz5LXxCgpzOoMXjpAQ8rCrEXvJo8=";
    }
    {
      name = "password-generator";
      hash = "sha256-AtewnNow7ca7z4TwJyW0Mj5ZdYJiaIEQatbc22+9dG8=";
    }
    {
      name = "toothpick";
      hash = "sha256-5dG142RxMuSqShcmLkY348zKsNJCGhRBwck3hrO+4Nk=";
    }
    {
      name = "nixpkgs-search";
      hash = "sha256-ivazmD3e9qeJcUCJDDJaUXcmCNUm+9/3gpC6pVxhYNQ=";
    }
    {
      name = "gif-search";
      hash = "sha256-neenXhjjQ5Xayt/SPqq+Y3kPytWgOMZmKPfSn6BJN84=";
    }
    {
      name = "google-calendar";
      hash = "sha256-HfCBeObeux4HVLWgp+hy3u+A/CDJINlEByddGuMa8fA=";
    }
    {
      name = "notion";
      hash = "sha256-b3XxoEU+rxUU1khQj47a4fBgYbGpQ2TaWLTaRaN3hAs=";
    }
    {
      # Vicinae-adapted fork of Raycast's spotify-player (uses your own Spotify
      # Developer App credentials instead of Raycast's OAuth proxy).
      name = "spotify-player";
      owner = "JoaquimCassano";
      repo = "vicinae-spotify-extension";
      rev = "8a84835c0ce2d49155a36664fc465da451aac689";
      hash = "sha256-newej3b9Hpg9Zabdz6Vw4CLBkoeni2Oa2o6yCGZB9Yg=";
    }
    {
      name = "audio-device";
      hash = "sha256-QboGEdzw0ZvNMrYBIrTb0qyMeAh08LMIzICV1p8jgAg=";
    }
    {
      name = "qr-code-scanner";
      hash = "sha256-wiMlX4XAtnfLqlnG4g7v3T+Wy0YLfWIpVvssZmOR8cM=";
    }
    # {
    #   name = "obsidian";
    #   hash = "sha256-BaKzu1vvwXmqvWpTJqb3sxTgs4XUkZj7tiQOZUW8Ew4=";
    # }
    {
      name = "kill-process";
      hash = "sha256-PPnN5JhaGXSFsjZFwUDgV0eECHM9ygHIfsfte9Yk32Y=";
    }
  ];
}
