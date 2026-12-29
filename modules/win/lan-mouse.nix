## Reusable Windows Lan Mouse module.
## Installs the bundled Lan Mouse Windows release via nix-win, renders its
## shared desk topology config from `shared.lanMouse.windows.<hostName>`, and
## registers its login task via `desk.daemons`.
{
  self,
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.windot.lanMouse;

  spec = config.shared.lanMouse.windows.${cfg.hostName};
  release = (pkgs.callPackage (self + "/pkgs/_sources/generated.nix") {}).lan-mouse-windows-x86_64;
  # The release bundles lan-mouse.exe with the GTK DLLs it loads at start.
  package = pkgs.runCommand "lan-mouse-windows-${release.version}" {nativeBuildInputs = [pkgs.unzip];} ''
    mkdir -p $out/bin
    unzip -q ${release.src} -d $out/bin
  '';
  configFile = (pkgs.formats.toml {}).generate "lan-mouse-config.toml" spec.config;
  home = config.win.user.homeDirectory;
  directory = "${home}\\AppData\\Local\\lan-mouse";
in {
  options.windot.lanMouse = {
    enable = mkEnableOption "Lan Mouse desk daemon";

    hostName = mkOption {
      type = types.str;
      default = config.hostSpec.hostName;
      description = "Host key under shared.lanMouse.windows for this Windows machine.";
    };
  };

  config = mkIf cfg.enable {
    # %LOCALAPPDATA%\lan-mouse\bin, next to the config, log and certificate.
    win.packages.lan-mouse.package = package;

    # Under "home", not "appdata-local": nix-win copies the files tree into the
    # toplevel before win.packages, read-only, and that second copy then fails
    # silently on any root both trees share. nix-win's own Windows Terminal
    # module places AppData files the same way.
    win.files."AppData/Local/lan-mouse/config.toml".source = configFile;

    desk.daemons.${spec.task.name} = {
      executable = "${home}\\${spec.executable}";
      arguments = ''-c "${directory}\config.toml" daemon'';
      log = "${directory}\\daemon.log";
      processes = ["lan-mouse"];
      inherit (spec.task) runLevel restartCount restartIntervalMinutes;
    };
  };
}
