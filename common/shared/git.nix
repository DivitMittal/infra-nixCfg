## Shared Git option layer, consumed by both Home Manager
## (home/tty/vcs/git/git.nix) and nix-win (common/hosts/win/dotfiles.nix).
{
  config,
  lib,
  ...
}: {
  options.shared.git = {
    settings = lib.mkOption {
      type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
      default = {};
      description = "Shared git config sections (rendered to INI by HM and nix-win).";
    };

    attributes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Shared global gitattributes rules.";
    };

    ignores = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Shared global gitignore patterns.";
    };
  };

  config.shared.git = {
    settings = {
      user = {
        name = lib.mkDefault config.hostSpec.userFullName;
        email = lib.mkDefault config.hostSpec.email.dev;
      };
      alias = {
        last = "log -1 HEAD";
        graph = "log --graph --all --full-history --pretty=format:'%Cred%h%Creset %ad %s %C(yellow)%d%Creset %C(bold blue)<%an>%Creset' --date=short";
        unstage = "restore --staged";
        clean-U-dr = "clean -d -x -f -n";
        clean-U = "clean -d -x -f";
      };
      core = {
        autocrlf = false;
        eol = "lf";
        symlinks = true;
      };
      diff = {
        algorithm = "histogram";
        colorMoved = "plain";
      };
      push = {
        default = "simple";
        followTags = true;
        autoSetupRemote = true;
      };
      init = {
        defaultBranch = "main";
      };
      fetch = {
        prune = true;
        fsckObjects = true;
      };
      pull = {
        rebase = true;
      };
      rebase = {
        updateRefs = true;
        autoStash = true;
      };
      rerere = {
        enabled = true;
        autoupdate = true;
      };
      grep = {
        lineNumber = true;
      };
      help = {
        autocorrect = "1";
      };
      merge = {
        conflictstyle = "zdiff3";
      };
      color = {
        ui = "auto";
      };
    };

    attributes = [
      "* text=auto eol=lf"
      "*.hh text"
      "*.cc text"
      "*.icc text"
      "*.tcc text"
      "*.h text"
      "*.c text"
      "*akefile text"
      "*.txt text"
      "*.man text"
      "*.sh text"
      "*.bat text"
      "*.java text"
      "*.groovy text"
      "*.py text"
      "*.rb text"
      "*.cs text"
      "*.html text"
      "*.xml text"
      "*.log text"
      "*.ini text"
      "*.nsi text"
      "*.w3f text"
      "*.w3p text"
      "*.w3t text"
      "*.doc binary"
      "*.xls binary"
      "*.ppt binary"
      "*.dot binary"
      "*.mpp binary"
      "*.docx binary"
      "*.xlsx binary"
      "*.pptx binary"
      "*.dotx binary"
      "*.mppx binary"
      "*.rtf binary"
      "*.pdf binary"
      "*.jpg binary"
      "*.jpeg binary"
      "*.png binary"
      "*.gif binary"
      "*.GIF binary"
      "*.bmp binary"
      "*.ico binary"
      "*.eps binary"
      "*.ps binary"
      "*.jar binary"
      "*.tgz binary"
      "*.zip binary"
      "*.gz binary"
      "*.svg binary"
      "*.ttf binary"
      "*.woff binary"
      "*.woff2 binary"
    ];

    ignores = [
      # OS
      ".DS_Store"
      ".DS_Store?"
      "._*"
      ".Spotlight-V100"
      ".Trashes"
      "Desktop.ini"
      "desktop.ini"
      "Thumbs.db"
      "ehthumbs.db"
      "$RECYCLE.BIN/"

      # Shell history
      ".bash_history"
      ".zsh_history"

      # Editors
      ".viminfo"
      "*.swp"
      "*.swo"
      "*~"
      ".idea/"
      ".vscode/"
      "*.suo"
      "*.user"
      ".vs/"

      # Build / Runtime
      "__pycache__/"
      "*.pyc"
      "*.pyo"
      "node_modules/"
      ".direnv/"
      "result"
      "result-*"
      "log/"
      "logs/"
      "*.log"
      "*.tmp"
      "*.temp"

      # Secrets
      ".env"
      ".env.*"
      "*.pem"
      "*.key"
      "!*.pub"

      # Docker
      ".dockerignore"

      # Personal notes
      "TODO.md"
      "todo.txt"

      # Git worktrees kept inside the project directory
      ".worktrees/"
    ];
  };
}
