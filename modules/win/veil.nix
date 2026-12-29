## Reusable Windows video wallpaper module.
## Installs veil.exe and the video via nix-win to %LOCALAPPDATA%\veil and
## registers Veil as a `desk.daemons` login task. Veil hibernates while a
## maximized window covers the desktop, and on battery.
{
  self,
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.windot.veil;

  source = (pkgs.callPackage (self + "/pkgs/_sources/generated.nix") {}).veil-windows-x86_64;
  package = pkgs.runCommand "veil-windows-${source.version}" {} ''
    install -Dm755 ${source.src} $out/bin/veil.exe
    install -Dm644 ${cfg.video} $out/share/wallpaper.mp4
  '';
  directory = "${config.win.user.homeDirectory}\\AppData\\Local\\veil";
in {
  options.windot.veil = {
    enable = mkEnableOption "Veil video wallpaper";

    video = mkOption {
      type = types.path;
      description = "MP4 to loop as the wallpaper.";
    };

    arguments = mkOption {
      type = types.listOf types.str;
      default = ["--monitor-mode" "duplicate" "--gpu" "low-power"];
      description = "Extra veil.exe arguments.";
    };
  };

  config = mkIf cfg.enable {
    win.packages.veil.package = package;

    desk.daemons.Veil = {
      executable = "${directory}\\bin\\veil.exe";
      arguments = lib.concatStringsSep " " (cfg.arguments ++ [''"${directory}\share\wallpaper.mp4"'']);
      log = "${directory}\\daemon.log";
      processes = ["veil"];
      inbound = false;
    };
  };
}
