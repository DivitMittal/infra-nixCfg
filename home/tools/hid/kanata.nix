{
  pkgs,
  lib,
  inputs,
  hostPlatform,
  ...
}: let
  configFile = inputs.TLTR + "/kanata/tltr.kbd";
in {
  imports = [inputs.kanata-tray.homeManagerModules.kanata-tray];

  home.packages =
    [pkgs.kanata-with-cmd]
    # Launch helper for kanata-tray + the Karabiner VirtualHID daemon (macOS only).
    ++ lib.optional hostPlatform.isDarwin pkgs.customDarwin.kanata-tray-daemon;

  programs.kanata-tray = {
    enable = true;
    # Upstream flake dropped x86_64-darwin from its systems; build it ourselves
    package = lib.mkIf (hostPlatform.system == "x86_64-darwin") (
      pkgs.callPackage "${inputs.kanata-tray}/nix/package.nix" {self = inputs.kanata-tray;}
    );

    settings = {
      general = {
        allow_concurrent_presets = false;
      };
      defaults = {
        kanata_executable = "${pkgs.kanata-with-cmd}/bin/kanata";
        tcp_port = 5830;
      };
      presets = {
        TLTR = {
          kanata_config = "${configFile}";
          autorun = true;
          extra_args = ["--nodelay"];
        };
      };
    };
  };
}
