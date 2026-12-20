# PassKeeZ: Linux UHID virtual FIDO2/Passkey authenticator backed by the
# Syncthing-synced ~/Sync/passkeys.kdbx (shared with KeeForge on Darwin and
# KeePassDX on Android). System-side uhid module, fido group, and udev rule
# live in common/hosts/nixos/desktop.nix.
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
    };
    Service = {
      ExecStart = "${passkeez}/bin/passkeez";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = ["sway-session.target"];
  };
}
