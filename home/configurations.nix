{
  mkCfg,
  profiles,
}: let
  mkHome = hostName: system: additionalModules:
    mkCfg {
      class = "home";
      inherit hostName system additionalModules;
    };
  rexModule = ./tty/_rex-server.nix;
  vpsModules = profiles.headless ++ [rexModule];
  lazyModule = {infra.lazyPackages.enable = true;};
  wslModules = profiles.ttyDev ++ [lazyModule];
in {
  # Darwin
  L1 = mkHome "L1" "x86_64-darwin" (profiles.full ++ [lazyModule]);
  ASL1 = mkHome "ASL1" "aarch64-darwin" (profiles.full ++ [lazyModule]);

  # Linux workstations and guests
  L2 = mkHome "L2" "x86_64-linux" (profiles.full ++ [lazyModule]);
  L1N = mkHome "L1N" "x86_64-linux" (profiles.full
    ++ [
      lazyModule
      ({pkgs, ...}: {
        programs.deferredApps.cliPackages = [pkgs.ncdu];
      })
    ]);
  ASL1N = mkHome "ASL1N" "aarch64-linux" (profiles.full ++ [lazyModule]);
  # Both WSL distros share the same ttyDev/ai-nixCfg Home Manager deployment.
  # home/tty/wsl.nix keeps Windows dotfile sync strictly on WSL so nix-win stays
  # the single owner on L2.
  WSL = mkHome "WSL" "x86_64-linux" wslModules;
  L2W = mkHome "L2W" "x86_64-linux" (wslModules
    ++ [
      ({
        lib,
        pkgs,
        ...
      }: {
        # Nightly yazi compiles from source, and that thrashes L2's 4 GB WSL VM
        # until it stops responding. Use the cached nixpkgs build.
        programs.yazi.package = lib.mkForce pkgs.yazi;
        hostSpec = {
          username = lib.mkForce "vanee";
          home = lib.mkForce "/home/vanee";
        };
      })
    ]);
  colima = mkHome "colima" "x86_64-linux" (profiles.ttyDev ++ [lazyModule]);
  colima-arm = mkHome "colima-arm" "aarch64-linux" (profiles.ttyDev ++ [lazyModule]);

  # Home-lab agent boxes. Both get ai-nixCfg's agent CLIs through tty.
  # kolu is off by default in term-nixCfg; opt in per host with `{services.kolu.enable = true;}`.
  T2 = mkHome "T2" "x86_64-linux" (profiles.full
    ++ [
      rexModule
      lazyModule
      # {services.kolu.enable = true;}
    ]);
  T3 = mkHome "T3" "x86_64-linux" (profiles.ttyDev
    ++ [
      rexModule
      ./tty/_rex-lan.nix
      ./tty/_rex-seed-ssh.nix
      # {services.kolu.enable = true;}
    ]);

  # Headless servers
  MON1 = mkHome "MON1" "x86_64-linux" profiles.headless;
  VPS0 = mkHome "VPS0" "aarch64-linux" vpsModules;
  VPS1 = mkHome "VPS1" "x86_64-linux" vpsModules;
  VPS2 = mkHome "VPS2" "x86_64-linux" vpsModules;

  # Droid
  M1 = mkHome "M1" "aarch64-linux" profiles.tty;
}
