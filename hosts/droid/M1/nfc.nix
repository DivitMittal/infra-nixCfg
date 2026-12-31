{pkgs, ...}: let
  nfc = ../../android/M1/nfc;
  hosts = pkgs.writeText "m1-nfc-hosts.txt" (builtins.concatStringsSep "\n" (builtins.fromJSON (builtins.readFile (nfc + "/hosts.json"))) + "\n");
  m1-nfc = pkgs.writeShellApplication {
    name = "m1-nfc";
    runtimeInputs = with pkgs; [coreutils gnugrep];
    text = ''
      export M1_NFC_HOSTS=${hosts}
      exec ${pkgs.bash}/bin/bash ${nfc + "/m1-nfc.sh"} "$@"
    '';
  };
in {
  # NFC host cards (hosts/android/M1/nfc). MacroDroid's NFC trigger runs, as root,
  # `am startservice` on com.termux.launcher.nix/com.termux.app.RunCommandService with the
  # launcher's namespaced action/extras (com.termux.launcher.nix.RUN_COMMAND*): path
  # /data/data/com.termux.launcher.nix/files/usr/bin/login, arguments `m1-nfc,<tag text>`.
  # login enters the proot, where m1-nfc is on PATH.
  environment.packages = [m1-nfc];

  # RUN_COMMAND is refused without this (read from ~/.termux/termux.properties when the
  # command arrives). Only the one key is touched; the rest stays app-managed.
  home-manager.config = {lib, ...}: {
    home.activation.allowExternalApps = lib.hm.dag.entryAfter ["writeBoundary"] ''
      props="$HOME/.termux/termux.properties"
      if ! grep -qsx 'allow-external-apps *= *true' "$props"; then
        $DRY_RUN_CMD mkdir -p "$HOME/.termux"
        $DRY_RUN_CMD sed -i '/^ *allow-external-apps *=/d' "$props" 2>/dev/null || true
        $DRY_RUN_CMD sh -c 'echo "allow-external-apps = true" >> "$1"' sh "$props"
      fi
    '';
  };
}
