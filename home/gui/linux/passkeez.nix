# PassKeeZ: Linux UHID virtual FIDO2/Passkey authenticator backed by the
# Syncthing-synced ~/Sync/passkeys.kdbx (shared with KeeForge on Darwin and
# Keepass2Android on Android). System-side uhid module, fido group, and udev rule
# live in hosts/nixos/_desktop/desktop.nix.
{
  config,
  pkgs,
  ...
}: let
  inherit (pkgs.custom) passkeez zigenity;
in {
  home.packages = [
    passkeez
    zigenity
  ];

  # PassKeeZ requires a KDBX4 database using Argon2d/Argon2id.
  # mlock stays false (upstream default): locking Argon2/KDBX memory requires
  # raising RLIMIT_MEMLOCK above the default user systemd limit.
  home.file.".passkeez/config.json".text = builtins.toJSON {
    db_path = "${config.home.homeDirectory}/Sync/passkeys.kdbx";
    lang = "english";
    mlock = false;
    tout_up = 10;
    tout_db = 60;
  };

  # Bound to Sway like UniClipboard/Lan Mouse so zigenity dialogs inherit
  # WAYLAND_DISPLAY/DISPLAY when a browser triggers a passkey request.
  systemd.user.services.passkeez = {
    Unit = {
      Description = "PassKeeZ FIDO2 virtual authenticator";
      PartOf = ["graphical-session.target"];
      After = ["graphical-session.target"];
      ConditionPathExists = [
        "/dev/uhid"
        "${config.home.homeDirectory}/Sync/passkeys.kdbx"
      ];
      StartLimitIntervalSec = 60;
      StartLimitBurst = 5;
    };
    Service = {
      ExecStart = "${passkeez}/bin/passkeez";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = ["sway-session.target"];
  };
}
