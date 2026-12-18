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
in {
  # Darwin
  L1 = mkHome "L1" "x86_64-darwin" (profiles.full ++ [./media/music/_btr13-profile.nix ./media/music/_aura-profile.nix]);
  ASL1 = mkHome "ASL1" "aarch64-darwin" (profiles.full ++ [./media/music/_btr13-profile.nix]);

  # Linux workstations and guests
  L2 = mkHome "L2" "x86_64-linux" profiles.full;
  L1N = mkHome "L1N" "x86_64-linux" profiles.full;
  ASL1N = mkHome "ASL1N" "aarch64-linux" profiles.full;
  WSL = mkHome "WSL" "x86_64-linux" profiles.ttyDev;
  colima = mkHome "colima" "x86_64-linux" profiles.ttyDev;
  colima-arm = mkHome "colima" "aarch64-linux" profiles.ttyDev;

  # Home-lab agent boxes. Both get ai-nixCfg's agent CLIs through tty.
  T2 = mkHome "T2" "x86_64-linux" (profiles.full ++ [rexModule]);
  T3 = mkHome "T3" "x86_64-linux" (profiles.ttyDev ++ [rexModule ./tty/_rex-lan.nix ./tty/_rex-seed-ssh.nix]);

  # Headless servers
  MON1 = mkHome "MON1" "x86_64-linux" profiles.headless;
  VPS0 = mkHome "VPS0" "aarch64-linux" vpsModules;
  VPS1 = mkHome "VPS1" "x86_64-linux" vpsModules;
  VPS2 = mkHome "VPS2" "x86_64-linux" vpsModules;

  # Droid
  M1 = mkHome "M1" "aarch64-linux" profiles.tty;
}
