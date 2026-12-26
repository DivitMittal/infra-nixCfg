{
  pkgs,
  config,
  lib,
  ...
}: let
  inherit (lib) mkIf;
in {
  home.sessionVariables.GIT_HOSTING = mkIf config.programs.git.enable "git@github.com:${config.programs.git.settings.user.name}";

  programs.fish.shellAbbrs = mkIf (config.programs.fish.enable && config.programs.git.enable) {
    gs = {
      expansion = "git status";
      position = "command";
    };
    gph = {
      expansion = "git push";
      position = "command";
    };
    gpl = {
      expansion = "git pull";
      position = "command";
    };
    gf = {
      expansion = "git fetch";
      position = "command";
    };
    gc = {
      expansion = "git commit -m \"\"";
      position = "command";
    };
    ga = {
      expansion = "git add";
      position = "command";
    };
  };

  programs.zsh.zsh-abbr.abbreviations = mkIf (config.programs.zsh.enable && config.programs.git.enable) {
    gs = "git status";
    gph = "git push";
    gpl = "git pull";
    gf = "git fetch";
    gc = "git commit -m \"\"";
    ga = "git add";
  };

  programs.git = {
    enable = true;
    package = pkgs.gitFull;
    lfs.enable = true;

    # Shared with Windows hosts via common/shared/git.nix.
    settings = lib.mkMerge [
      config.shared.git.settings
      {
        core = {
          ignorecase = true;
          filemode = false;
          editor = "${config.home.sessionVariables.VISUAL}";
          excludesfile = "${config.xdg.configHome}/git/ignore";
        };
        # Index v4, no trailing index hash, and the untracked cache. core.fsmonitor
        # is left off: it only pays for itself in huge repos (slower at 800 files,
        # faster at 50k) and runs a daemon per worktree. Enable it per repo.
        feature.manyFiles = true;
        fetch.writeCommitGraph = true;
        http.sslCAInfo = "/etc/ssl/certs/ca-certificates.crt";
      }
      # SSH commit signing. This module is shared by every host, so gate it on
      # the one that has the key: elsewhere a missing key would fail each commit.
      (mkIf (config.hostSpec.hostName == "L1") {
        gpg.format = "ssh";
        gpg.ssh.allowedSignersFile = "${config.xdg.configHome}/git/allowed_signers";
        user.signingkey = "${config.home.homeDirectory}/.ssh/github/id_ed25519.pub";
        commit.gpgsign = true;
      })
    ];

    inherit (config.shared.git) attributes ignores;
  };

  programs.delta = {
    enable = true;
    enableGitIntegration = config.programs.git.enable;
    package = pkgs.delta;

    options = {
      features = "custom-delta";
      custom-delta = {
        commit-decoration-style = "bold yellow box ul";
        file-decoration-style = "none";
        file-style = "bold yellow ul";
        paging = "always";
      };

      whitespace-error-style = "22 reverse";
    };
  };
}
