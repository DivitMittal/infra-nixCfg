# Aven from the launcher: add a task without opening a terminal, and see what
# is due. Two script commands on every platform Vicinae runs on through Home
# Manager, over the `aven` CLI that ai-nixCfg installs.
{
  config,
  lib,
  pkgs,
  inputs,
  hostPlatform,
  ...
}: let
  # Aven takes the project from the working directory and refuses a task when
  # there is none, which is always the case here. It creates this one on first
  # use; aven-tock in PKMS falls back to the same name.
  project = "inbox";

  # Vicinae identifies a script by its file name, so aliases and shortcuts set
  # on `add-task` or `due-tasks` survive rebuilds.
  mkScript = name:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [
        inputs.ai-nixCfg.packages.${hostPlatform.system}.aven
        pkgs.coreutils
        pkgs.jq
      ];
      # Vicinae runs as a launchd/systemd user service without the shell's
      # variables. Name them so this is the database the terminal uses.
      runtimeEnv = {
        XDG_CONFIG_HOME = config.xdg.configHome;
        XDG_STATE_HOME = config.xdg.stateHome;
        AVEN_CAPTURE_PROJECT = project;
      };
      text = lib.readFile ./aven/${name}.sh;
    };
in {
  programs.vicinae.settings.providers.scripts.preferences.customDirs =
    map (name: "${mkScript name}/bin") ["add-task" "due-tasks"];
}
