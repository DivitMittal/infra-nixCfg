## Aven: local-first task manager. The TUI (`aven`) is the human side; agents
## use the same queue through the CLI and the skill ai-nixCfg ships.
{
  pkgs,
  lib,
  hostPlatform,
  inputs,
  ...
}: let
  customPkgs = inputs.ai-nixCfg.packages.${hostPlatform.system};
in {
  # Same derivation ai-nixCfg's tasks.nix installs for agents, so home-manager
  # sees one store path. Guarded until the ai-nixCfg lock includes it.
  home.packages = lib.optional (customPkgs ? aven) customPkgs.aven;

  # Aven reads a symlinked config.yaml but never edits it, so `aven config set`
  # refuses here: change settings in this file instead.
  xdg.configFile."aven/config.yaml".source = (pkgs.formats.yaml {}).generate "aven-config.yaml" {
    # Version is pinned by Nix; skip the TUI's release checks and update badge
    update.automatic_checks = false;
  };
}
