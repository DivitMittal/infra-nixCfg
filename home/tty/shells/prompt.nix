{
  pkgs,
  lib,
  config,
  ...
}: let
  inherit (lib) mkAfter mkIf;
in {
  programs.bash = mkIf config.programs.bash.enable {
    initExtra = mkAfter ''
      if [ "`id -u`" -eq 0 ]; then # ckeck for root user
        PS1="\[\e[1;31m\]\u\[\e[1;36m\]\[\033[m\]@\[\e[1;36m\]\h\[\033[m\]:\[\e[0m\]\[\e[1;32m\][\w]> \[\e[0m\]"
      else
        PS1="\[\e[1m\]\u\[\e[1;36m\]\[\033[m\]@\[\e[1;36m\]\h\[\033[m\]:\[\e[0m\]\[\e[1;32m\][\w]> \[\e[0m\]"
      fi
    '';
  };

  programs.zsh = mkIf config.programs.zsh.enable {
    initContent = mkAfter "PS1='%F{cyan}%~%f %# '";
  };

  home.sessionVariables = {
    STARSHIP_LOG = "error";
  };

  programs.starship = {
    enable = true;
    package = pkgs.starship;

    enableFishIntegration = config.programs.fish.enable;
    enableZshIntegration = false;
    enableBashIntegration = false;
    enableNushellIntegration = false;
    enableInteractive = true;

    # Shared with Windows hosts via common/shared/starship.nix.
    settings = config.shared.starship.settings;
  };
}
