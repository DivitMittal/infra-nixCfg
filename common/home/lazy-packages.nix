# Cross-platform deferred installation options & shared wiring.
#
# Imports `deferred-apps` on both Linux and Darwin:
# - `programs.deferredApps.cliPackages` (`cliOnly = true`) produces pure bash
#   wrappers with no desktop/icon dependencies and works on both platforms.
# - Linux GUI apps use `programs.deferredApps.extraApps`.
# - Darwin GUI .app bundles use `lib.custom.mkDeferredDarwinApp`.
{
  config,
  inputs,
  lib,
  ...
}: let
  cfg = config.infra.lazyPackages;
  mkCategoryOption = description:
    lib.mkOption {
      type = lib.types.bool;
      default = cfg.enable;
      defaultText = lib.literalExpression "config.infra.lazyPackages.enable";
      inherit description;
    };
in {
  imports = [
    inputs.deferred-apps.homeManagerModules.default
  ];

  options.infra.lazyPackages = {
    enable = lib.mkEnableOption "telemetry-driven deferred installation for rarely used packages";

    cli = mkCategoryOption "defer rarely-used CLI tools (cloud, k8s, comms, cleanup, media)";
    cad = mkCategoryOption "defer heavy CAD / 3D applications (KiCad, FreeCAD, Blender)";
    creative = mkCategoryOption "defer heavy creative / ebook applications (Calibre, GIMP, MuseScore)";
    office = mkCategoryOption "defer rarely-used LibreOffice suite (ONLYOFFICE and Excel stay eager)";
    browsers = mkCategoryOption "defer rarely-used privacy browsers (Tor Browser, Mullvad Browser)";
    wine = mkCategoryOption "defer Wine Staging on Darwin";

    # Backwards-compatible per-app override introduced in the L1N pilot.
    blender = lib.mkOption {
      type = lib.types.bool;
      default = cfg.cad;
      defaultText = lib.literalExpression "config.infra.lazyPackages.cad";
      description = "Whether to defer Blender installation.";
    };
  };

  config = {
    programs.deferredApps = {
      enable = lib.mkDefault (cfg.enable || cfg.cli || cfg.cad || cfg.creative || cfg.office || cfg.browsers || cfg.blender);
      # Keep the host's existing desktop icon theme and avoid pulling
      # papirus-icon-theme (~1 GB, Linux-only) on Darwin or headless profiles.
      iconTheme.enable = lib.mkDefault false;
      # Allow nix-collect-garbage to reclaim idle realized packages.
      gcRoot = lib.mkDefault false;
    };
  };
}
