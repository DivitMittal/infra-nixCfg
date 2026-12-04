{
  config,
  lib,
  hostPlatform,
  ...
}: {
  programs.home-manager.enable = true; # home-manager standalone

  home.stateVersion = lib.mkDefault "26.05";

  home = {
    username = lib.mkDefault config.hostSpec.username;
    homeDirectory = lib.mkDefault config.hostSpec.home;
    preferXdgDirectories = true;
    # x86_64-darwin builds packages from the nixpkgs-2605 pin on purpose (see
    # flake/builders/mkCfg.nix), so the version mismatch there is expected.
    enableNixpkgsReleaseCheck = hostPlatform.system != "x86_64-darwin";
    language.base = "en_US.UTF-8";
  };

  ## home-manager manual
  manual = {
    html.enable = true;
    manpages.enable = true;
    json.enable = false;
  };

  xdg.enable = true;
  news.display = "show";

  # Claude Code lives under XDG (the 26.11 default). HM exports
  # CLAUDE_CONFIG_DIR, and Claude then keeps .claude.json inside it too.
  programs.claude-code.configDir = lib.mkDefault "${config.xdg.configHome}/claude";

  # One-time move of legacy state before HM writes into the new dir. Skips
  # anything already present at the destination rather than overwriting it.
  home.activation.migrateClaudeToXdg = let
    dir = config.programs.claude-code.configDir;
    home = config.home.homeDirectory;
  in
    lib.hm.dag.entryBefore ["writeBoundary"] ''
      if [ -d "${home}/.claude" ] && [ ! -L "${home}/.claude" ] && [ ! -e "${dir}" ]; then
        run mkdir -p "$(dirname "${dir}")"
        run mv "${home}/.claude" "${dir}"
      fi
      if [ -f "${home}/.claude.json" ] && [ ! -e "${dir}/.claude.json" ]; then
        run mkdir -p "${dir}"
        run mv "${home}/.claude.json" "${dir}/.claude.json"
      fi
      if [ -e "${home}/.claude" ] || [ -e "${home}/.claude.json" ]; then
        warnEcho "Legacy ~/.claude or ~/.claude.json still present; merge into ${dir} by hand."
      fi
    '';
}
