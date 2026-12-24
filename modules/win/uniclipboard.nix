## Reusable Windows UniClipboard (Unic v2) module.
## Installs unic.exe and unicd.exe via nix-win to %LOCALAPPDATA%\uniclipboard\bin
## (added to user PATH so `unic device add` works from any terminal) and
## registers `unicd.exe` as a `desk.daemons` login task.
{
  self,
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.windot.uniclipboard;

  source = (pkgs.callPackage (self + "/pkgs/_sources/generated.nix") {}).uniclipboard-cli-x86_64-windows;
  # npm-style tarball: package/bin/{unic,unicd}.exe.
  package = pkgs.runCommand "uniclipboard-cli-windows-${source.version}" {} ''
    mkdir -p $out/bin
    tar -xzf ${source.src} --strip-components=2 -C $out/bin package/bin/unic.exe package/bin/unicd.exe
  '';
  directory = "${config.win.user.homeDirectory}\\AppData\\Local\\uniclipboard";
in {
  options.windot.uniclipboard = {
    enable = mkEnableOption "UniClipboard (Unic v2) desk daemon";

    taskName = mkOption {
      type = types.str;
      default = "UniClipboard";
      description = "Scheduled task name registered under desk.daemons.";
    };
  };

  config = mkIf cfg.enable {
    # Lands in %LOCALAPPDATA%\uniclipboard\bin, which nix-win adds to the user
    # PATH so `unic device add` works from any terminal.
    win.packages.uniclipboard.package = package;

    desk.daemons.${cfg.taskName} = {
      # unicd runs in the foreground and holds the network sockets itself.
      executable = "${directory}\\bin\\unicd.exe";
      log = "${directory}\\daemon.log";
      processes = ["unicd" "uniclip" "uniclipd"];
    };
  };
}
