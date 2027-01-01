# Narrows a release's cached package lists down to what one image installs.
# Called by `nix run .#openwrt-lock` (openwrt-images.nix).
{
  lib,
  imagebuilder,
  cachePath,
  release,
  target,
  variant,
  profile,
  packages,
}: let
  openwrtLib = import (imagebuilder + "/openwrt-lib.nix") {inherit lib;};
  cache = import (imagebuilder + "/cached-packages.nix") {
    inherit openwrtLib release target variant cachePath;
  };
  inherit (import (imagebuilder + "/files.nix") {
    inherit lib openwrtLib cache;
    fetchurl = throw "locking must not fetch packages";
    callPackages2nix = throw "a package list was not parsed";
  }) allPackages expandDeps;

  # Same selection as the imagebuilder's builder.nix.
  installed = lib.genAttrs (expandDeps allPackages (
    cache.profiles.default_packages
    ++ cache.profiles.profiles.${profile}.device_packages
    ++ packages
  )) (_: null);

  narrow = list: list // {packages = lib.intersectAttrs installed list.packages;};
  raw = (openwrtLib.getCachedRelease release cachePath).targets.${target}.${variant};
in {
  inherit release;
  cache =
    raw
    // {
      kmods = lib.mapAttrs (_: narrow) raw.kmods;
      corePackages = narrow raw.corePackages;
      feeds = raw.feeds // {feeds = lib.mapAttrs (_: narrow) raw.feeds.feeds;};
    };
}
