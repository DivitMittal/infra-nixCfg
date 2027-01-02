# Check user services, sockets and timers at evaluation time
# (lib/systemd-lint.nix).
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  cfg = config.systemd.user;

  lint = import ../../lib/systemd-lint.nix {
    inherit lib;
    systemdNix = inputs.systemd-nix.lib;
    inherit (pkgs) systemd;
  };

  # home-manager leaves these out of the unit file.
  isWritten = _: value: value != null && value != [];

  unitsOf = kind:
    lib.mapAttrs' (name: unit:
      lib.nameValuePair "${name}.${kind}" (lib.mapAttrs (_: lib.filterAttrs isWritten) unit))
    cfg."${kind}s";
in {
  warnings = lib.mkIf cfg.enable (lint {"user " = lib.mergeAttrsList (map unitsOf ["service" "socket" "timer"]);});
}
