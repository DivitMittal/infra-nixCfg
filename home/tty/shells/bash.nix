{config, ...}: {
  programs.bash = {
    enable = true;

    historyControl = ["ignoreboth"];
    historyFile = "${config.xdg.configHome}/bash/.bash_history";
    historyIgnore = [
      "ls"
      "cd"
      "pwd"
      "exit"
      "clear"
      "history"
    ];

    # All interactive sessions
    initExtra = ''set -o vi # vi keybindings'';
  };
}
