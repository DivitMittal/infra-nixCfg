{
  pkgs,
  config,
  lib,
  ...
}: let
  # Home Manager's programs.atuin.daemon module asserts systemd or launchd. Hosts
  # without either (e.g. droid) run without a daemon: Atuin's own autostart times out
  # under proot, printing errors after every command.
  hasServiceManager = (config.systemd.user.enable or false) || (config.launchd.enable or false);

  # Propagate XDG and coding-agent config directories into the background daemon
  # (launchd/systemd user services do not inherit interactive shell sessionVariables),
  # so live thread capture finds XDG-relocated Claude Code, Codex, and Pi transcripts.
  daemonEnv =
    {
      XDG_CONFIG_HOME = config.xdg.configHome;
      XDG_DATA_HOME = config.xdg.dataHome;
      XDG_STATE_HOME = config.xdg.stateHome;
    }
    // lib.optionalAttrs (config.home.sessionVariables ? CLAUDE_CONFIG_DIR) {
      CLAUDE_CONFIG_DIR = toString config.home.sessionVariables.CLAUDE_CONFIG_DIR;
    }
    // lib.optionalAttrs (config.home.preferXdgDirectories && !(config.home.sessionVariables ? CLAUDE_CONFIG_DIR)) {
      CLAUDE_CONFIG_DIR = "${config.xdg.configHome}/claude";
    }
    // lib.optionalAttrs (config.home.sessionVariables ? CODEX_HOME) {
      CODEX_HOME = toString config.home.sessionVariables.CODEX_HOME;
    }
    // lib.optionalAttrs (config.home.preferXdgDirectories && !(config.home.sessionVariables ? CODEX_HOME)) {
      CODEX_HOME = "${config.xdg.configHome}/codex";
    }
    // lib.optionalAttrs (config.home.sessionVariables ? PI_CODING_AGENT_DIR) {
      PI_CODING_AGENT_DIR = toString config.home.sessionVariables.PI_CODING_AGENT_DIR;
    };
in {
  programs.atuin = {
    enable = true;
    package = pkgs.atuin;

    enableFishIntegration = config.programs.fish.enable;
    enableZshIntegration = config.programs.zsh.enable;
    enableBashIntegration = false;
    enableNushellIntegration = false;

    daemon.enable = hasServiceManager;

    settings = {
      ## where to store your database, default is your system data directory
      ## linux/mac: ~/.local/share/atuin/history.db
      ## windows: %USERPROFILE%/.local/share/atuin/history.db
      # db_path = "~/.history.db"

      ## where to store your encryption key, default is your system data directory
      ## linux/mac: ~/.local/share/atuin/key
      ## windows: %USERPROFILE%/.local/share/atuin/key
      # key_path = "~/.key"

      ## where to store your auth session token, default is your system data directory
      ## linux/mac: ~/.local/share/atuin/session
      ## windows: %USERPROFILE%/.local/share/atuin/session
      # session_path = "~/.session"

      dialect = "uk"; ## date format used, either "us" or "uk"

      ## default timezone to use when displaying time
      ## either "l", "local" to use the system's current local timezone, or an offset
      ## from UTC in the format of "<+|->H[H][:M[M][:S[S]]]"
      ## for example: "+9", "-05", "+03:30", "-01:23:45", etc.
      # timezone = "local"

      ## which search mode to use
      ## possible values: prefix, fulltext, fuzzy, daemon-fuzzy
      search_mode =
        if hasServiceManager
        then "daemon-fuzzy"
        else "fulltext";

      ## bind ctrl-t to `atuin resume` when threads.enabled is true
      ## (fzf shell integration is disabled in favor of fzf.fish Alt-* bindings)
      bind_ai_resume = true;

      ## which filter mode to use
      ## possible values: global, host, session, directory
      filter_mode = "global";

      ## With workspace filtering enabled, Atuin will filter for commands executed
      ## in any directory within a git repository tree (default: false)
      workspaces = true;

      ## which filter mode to use when atuin is invoked from a shell up-key binding
      ## the accepted values are identical to those of "filter_mode"
      ## leave unspecified to use same mode set in "filter_mode"
      filter_mode_shell_up_key_binding = "directory";

      ## which search mode to use when atuin is invoked from a shell up-key binding
      ## the accepted values are identical to those of "search_mode"
      ## leave unspecified to use same mode set in "search_mode"
      # search_mode_shell_up_key_binding = "fuzzy"

      ## which style to use
      ## possible values: auto, full, compact
      style = "compact";

      ## the maximum number of lines the interface should take up
      ## set it to 0 to always go full screen
      inline_height = 30;

      ## Invert the UI - put the search bar at the top , Default to `false`
      invert = false;

      ## enable or disable showing a preview of the selected command
      ## useful when the command is longer than the terminal width and is cut off
      show_preview = true;

      ## what to do when the escape key is pressed when searching
      ## possible values: return-original, return-query
      exit_mode = "return-original";

      ## possible values: emacs, subl
      # word_jump_mode = "emacs"

      ## characters that count as a part of a word
      # word_chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

      ## number of context lines to show when scrolling by pages
      # scroll_context_lines = 1

      ## use ctrl instead of alt as the shortcut modifier key for numerical UI shortcuts
      ## alt-0 .. alt-9
      # ctrl_n_shortcuts = false

      ## default history list format - can also be specified with the --format arg
      # history_format = "{time}\t{command}\t{duration}"

      ## prevent commands matching any of these regexes from being written to history.
      ## Note that these regular expressions are unanchored, i.e. if they don't start
      ## with ^ or end with $, they'll match anywhere in the command.
      ## For details on the supported regular expression syntax, see
      ## https://docs.rs/regex/latest/regex/#syntax
      # history_filter = [
      #   "^secret-cmd",
      #   "^innocuous-cmd .*--secret=.+"
      # ]

      ## prevent commands run with cwd matching any of these regexes from being written
      ## to history. Note that these regular expressions are unanchored, i.e. if they don't
      ## start with ^ or end with $, they'll match anywhere in CWD.
      ## For details on the supported regular expression syntax, see
      ## https://docs.rs/regex/latest/regex/#syntax
      # cwd_filter = [
      #   "^/very/secret/area"
      # ]

      ## Configure the maximum height of the preview to show.
      ## Useful when you have long scripts in your history that you want to distinguish
      ## by more than the first few lines.
      # max_preview_height = 4

      ## Configure whether or not to show the help row, which includes the current Atuin
      ## version (and whether an update is available), a keymap hint, and the total
      ## amount of commands in your history.
      show_help = false;

      ## Defaults to true. This matches history against a set of default regex, and will not save it if we get a match. Defaults include
      ## 1. AWS key id
      ## 2. Github pat (old and new)
      ## 3. Slack oauth tokens (bot, user)
      ## 4. Slack webhooks
      ## 5. Stripe live/test keys
      secrets_filter = true;

      ## Defaults to true. If enabled, upon hitting enter Atuin will immediately execute the command. Press tab to return to the shell and edit.
      # This applies for new installs. Old installs will keep the old behaviour unless configured otherwise.
      enter_accept = false;

      ## Defaults to "emacs".  This specifies the keymap on the startup of `atuin
      ## search`.  If this is set to "auto", the startup keymap mode in the Atuin
      ## search is automatically selected based on the shell's keymap where the
      ## keybinding is defined.  If this is set to "emacs", "vim-insert", or
      ## "vim-normal", the startup keymap mode in the Atuin search is forced to be
      ## the specified one.
      keymap_mode = "emacs";

      ## Cursor style in each keymap mode.  If specified, the cursor style is changed
      ## in entering the cursor shape.  Available values are "default" and
      ## "{blink,steady}-{block,underilne,bar}".
      keymap_cursor = {
        emacs = "steady-bar";
        vim_insert = "steady-bar";
        vim_normal = "steady-block";
      };

      # network_connect_timeout = 5
      # network_timeout = 5

      ## Timeout (in seconds) for acquiring a local database connection (sqlite)
      # local_timeout = 5

      ## Set this to true and Atuin will minimize motion in the UI - timers will not update live, etc.
      ## Alternatively, set env NO_MOTION=true
      # prefers_reduced_motion = false

      #[stats]
      # Set commands where we should consider the subcommand for statistics. Eg, kubectl get vs just kubectl
      #common_subcommands = [
      #  "cargo",
      #  "go",
      #  "git",
      #  "npm",
      #  "yarn",
      #  "pnpm",
      #  "kubectl",
      #]
      #
      # Set commands that should be totally stripped and ignored from stats
      #common_prefix = ["sudo"]

      ## Atuin Cloud / Hub E2EE record sync (private across your own devices;
      ## Hub team sharing stays opt-in via `atuin hub share` or per-repo `.atuin.lua`).
      auto_sync = true;
      sync_address = "https://api.atuin.sh";
      sync_frequency = "5m";
      sync.mode = "full";

      ## HM only sets daemon.enabled when daemon.enable = true
      daemon = lib.mkIf (!hasServiceManager) {enabled = false;};

      ## Atuin Threads: capture, index, sync, and resume coding agent sessions
      threads = {
        enabled = true;
        capture_tools = true;
        resume_chooser = true;
      };

      ## Keep MCP tool results free of feedback submission prompts
      mcp.feedback = false;
    };
  };

  ## Expose Atuin's local MCP server (cross-agent threads + shell history) to all
  ## harnesses wired through Home Manager's programs.mcp.
  programs.mcp.servers.atuin = lib.mkIf config.programs.mcp.enable {
    type = "stdio";
    command = lib.getExe config.programs.atuin.package;
    args = ["mcp"];
  };

  ## Jcode reads MCP servers from $JCODE_HOME/mcp.json (default ~/.jcode/mcp.json)
  ## rather than Home Manager's programs.mcp; merge `atuin` non-destructively so
  ## manually added servers in mcp.json are preserved.
  home.activation.jcodeAtuinMcp = lib.mkIf ((config.programs.jcode.enable or false) && config.programs.mcp.enable) (
    let
      jcodeHome = config.home.sessionVariables.JCODE_HOME or "${config.home.homeDirectory}/.jcode";
      mcpFile = "${jcodeHome}/mcp.json";
      atuinBin = lib.getExe config.programs.atuin.package;
    in
      lib.hm.dag.entryAfter ["writeBoundary"] ''
        if [[ ! -v DRY_RUN ]]; then
          ${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg jcodeHome}
          tmp=$(${pkgs.coreutils}/bin/mktemp)
          if [ -s ${lib.escapeShellArg mcpFile} ]; then
            src=${lib.escapeShellArg mcpFile}
          else
            src=/dev/null
          fi
          if ${pkgs.jq}/bin/jq -n \
            --slurpfile cur "$src" \
            --arg cmd ${lib.escapeShellArg atuinBin} \
            '(($cur[0] // {}) | if type == "object" then . else {} end)
              | .mcpServers = ((.mcpServers // {}) + { atuin: { command: $cmd, args: ["mcp"] } })' \
            > "$tmp"; then
            ${pkgs.coreutils}/bin/mv "$tmp" ${lib.escapeShellArg mcpFile}
          else
            ${pkgs.coreutils}/bin/rm -f "$tmp"
            exit 1
          fi
        fi
      ''
  );

  launchd.agents.atuin-daemon.config.EnvironmentVariables =
    lib.mkIf (config.launchd.enable or false) daemonEnv;

  systemd.user.services.atuin-daemon.Service.Environment =
    lib.mkIf (config.systemd.user.enable or false)
    (lib.mapAttrsToList (k: v: "${k}=${v}") daemonEnv);
}
