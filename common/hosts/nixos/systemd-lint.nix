# Warn at evaluation time about unit settings that systemd would log and
# ignore, such as a misspelled `ProtectHome=` or `MemoryMax = "768MB"`. NixOS
# passes both through, so the unit runs without the limit or the sandbox.
#
# Only the checker from systemd.nix is used, on the final values of the usual
# `systemd.*` options. Units are still written and built by NixOS.
{
  config,
  inputs,
  lib,
  ...
}: let
  systemdNix = inputs.systemd-nix.lib;
  version = lib.toInt (lib.versions.major config.systemd.package.version);
  checker = systemdNix.forVersion version;

  # Units that only extend a packaged one lack what makes them complete, so
  # just their directives are checked, not how they fit together.
  kinds = {
    service = {
      section = "Service";
      complete = settings: settings ? ExecStart;
    };
    socket = {
      section = "Socket";
      complete = settings: lib.any (lib.hasPrefix "Listen") (lib.attrNames settings);
    };
    timer = {
      section = "Timer";
      complete = settings: lib.any (lib.hasPrefix "On") (lib.attrNames settings);
    };
  };

  lint = scope: units: kind: {
    section,
    complete,
  }:
    lib.concatLists (lib.mapAttrsToList (name: unit: let
        settings = unit."${kind}Config";
        check =
          if complete settings
          then checker.checkUnit
          else checker.checkDropIn;
        result = check "${name}.${kind}" {
          Unit = unit.unitConfig;
          ${section} = settings;
        };
      in
        map (problem: "${scope}${name}.${kind}: ${problem}") (result.errors ++ result.warnings))
      (lib.filterAttrs (_: unit: unit.enable) units."${kind}s"));

  lintAll = scope: units: lib.concatLists (lib.mapAttrsToList (lint scope units) kinds);
in {
  # A systemd newer than the pinned schemas must not break evaluation.
  warnings =
    if lib.elem version systemdNix.supportedVersions
    then lintAll "" config.systemd ++ lintAll "user " config.systemd.user
    else ["systemd-lint: systemd-nix has no schema for systemd ${toString version}, so units aren't checked. Bump the input."];
}
