# Extension surface for nix-android devices (androidConfigurations.*).
#
# Upstream nix-android only converges what adb-shell primitives can reach
# (apps, settings, IMEs, permissions). Anything else a device needs, such as
# shared-storage payloads, settings imports or root tooling, is declared here
# as controller-side tools and tests. hosts/android/enum.nix lifts
# `extensions.packages` / `extensions.checks` into the flake's per-system
# `packages` / `checks`, so `nix run .#m1-keyboard` and `nix flake check`
# keep working.
#
# Modules may take `pkgs` (the controller's nixpkgs, set per system by
# enum.nix) and `flake` ({self, inputs}) as module arguments.
{
  config,
  lib,
  ...
}: let
  inherit (lib) mkOption types;
in {
  options.extensions = {
    prefix = mkOption {
      type = types.str;
      default = lib.toLower config.device.name;
      defaultText = lib.literalExpression "lib.toLower config.device.name";
      description = "Prefix for this device's flake package and check names.";
    };
    identity = mkOption {
      type = types.attrsOf types.str;
      default = {};
      example = {"ro.product.model" = "CPH2767";};
      description = ''
        getprop values the connected device must report. The default `identity`
        of every reconciler that checks the device before changing it.
      '';
    };
    packages = mkOption {
      type = types.lazyAttrsOf types.package;
      default = {};
      description = "Controller-side tools for this device, exported as flake packages.";
    };
    checks = mkOption {
      type = types.lazyAttrsOf types.package;
      default = {};
      description = "Device-free tests for this device, exported as flake checks.";
    };
  };
}
