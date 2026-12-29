# Warnings for unit settings that systemd would log and ignore, such as a
# misspelled `ProtectHome=` or `MemoryMax = "768MB"`, and for units that clash
# with each other. Only the checker from systemd.nix is used: units are still
# written and built by NixOS and home-manager.
{
  lib,
  systemdNix, # the systemd-nix input's `lib`
  systemd, # package to check against
}: let
  version = lib.toInt (lib.versions.major systemd.version);
  checker = systemdNix.forVersion version;

  # Units that only extend a packaged one lack what makes them complete, so
  # just their directives are checked, not how they fit together.
  isComplete = _: unit:
    unit ? Service.ExecStart
    || lib.any (lib.hasPrefix "Listen") (lib.attrNames (unit.Socket or {}))
    || lib.any (lib.hasPrefix "On") (lib.attrNames (unit.Timer or {}));

  # Through JSON, because store paths in a value would break the checker's
  # comparisons between units.
  plain = lib.mapAttrs (_: unit: builtins.fromJSON (builtins.unsafeDiscardStringContext (builtins.toJSON unit)));

  lint = units: let
    parts = lib.partition (name: isComplete name units.${name}) (lib.attrNames units);
    inherit ((checker.evalUnits {
      modules = [{units = plain (lib.getAttrs parts.right units);}];
    }).config.problems) errors warnings;
    # Services that packages provide aren't in `units`, so this says nothing.
    isUnseen = lib.hasInfix "which is not defined here";
  in
    map (problem: "${problem.unit}: ${problem.message}") errors
    ++ lib.filter (warning: !isUnseen warning) warnings
    ++ lib.concatMap (name: let
      result = checker.checkDropIn name units.${name};
    in
      map (problem: "${name}: ${problem}") (result.errors ++ result.warnings))
    parts.wrong;
in
  # Takes units by scope, as in
  # { "user " = { "name.service" = { Unit = {}; Service = {}; Install = {}; }; }; }.
  # A systemd newer than the pinned schemas must not break evaluation.
  scopes:
    if lib.elem version systemdNix.supportedVersions
    then lib.concatLists (lib.mapAttrsToList (scope: units: map (warning: "${scope}${warning}") (lint units)) scopes)
    else ["systemd-lint: systemd-nix has no schema for systemd ${toString version}, so units aren't checked. Bump the input."]
