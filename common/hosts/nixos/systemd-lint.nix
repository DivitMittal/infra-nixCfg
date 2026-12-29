# Check services, sockets and timers at evaluation time (lib/systemd-lint.nix).
{
  config,
  inputs,
  lib,
  ...
}: let
  lint = import ../../../lib/systemd-lint.nix {
    inherit lib;
    systemdNix = inputs.systemd-nix.lib;
    systemd = config.systemd.package;
  };

  unitsOf = cfg:
    lib.concatMapAttrs (kind: section:
      lib.mapAttrs' (name: unit:
        lib.nameValuePair "${name}.${kind}" {
          Unit = unit.unitConfig;
          ${section} = unit."${kind}Config";
          Install.Alias = unit.aliases;
        })
      (lib.filterAttrs (_: unit: unit.enable) cfg."${kind}s"))
    {
      service = "Service";
      socket = "Socket";
      timer = "Timer";
    };
in {
  warnings = lint {
    "" = unitsOf config.systemd;
    "user " = unitsOf config.systemd.user;
  };
}
