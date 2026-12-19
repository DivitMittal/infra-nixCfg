# Flake-aware REPL: `nix repl --file utils/repl.nix` (or the `repl` devshell command).
# Exposes: flake, inputs, lib, pkgs, every *Configurations set, and `host` /
# `cfg` / `opts` for the configuration matching this machine's hostname.
{
  path ? ../.,
  hostName ? null,
}: let
  flake = builtins.getFlake (toString path);
  system = builtins.currentSystem;
  # Unstable nixpkgs throws on x86_64-darwin; use the 26.05 pin there like mkCfg.
  pkgsInput =
    if system == "x86_64-darwin"
    then flake.inputs."nixpkgs-2605"
    else flake.inputs.nixpkgs;
  pkgs = pkgsInput.legacyPackages.${system};
  inherit (flake.inputs.nixpkgs) lib;

  currentHost =
    if hostName != null
    then hostName
    else let
      fromEnv = builtins.getEnv "NIX_REPL_HOST";
      fromFile =
        if builtins.pathExists /etc/hostname
        then lib.trim (builtins.readFile /etc/hostname)
        else "";
    in
      if fromEnv != ""
      then fromEnv
      else fromFile;

  configSets = lib.filterAttrs (n: _: lib.hasSuffix "Configurations" n) flake;
  hostCfgs = lib.foldl' (acc: n: acc // (flake.${n} or {})) {} [
    "nixOnDroidConfigurations"
    "darwinConfigurations"
    "nixosConfigurations"
  ];
  host = hostCfgs.${currentHost} or null;
in
  builtins
  // configSets
  // {
    inherit flake lib pkgs system currentHost host;
    inherit (flake) inputs;
    cfg =
      if host != null
      then host.config
      else null;
    opts =
      if host != null
      then host.options
      else null;
  }
