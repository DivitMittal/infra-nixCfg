{
  pkgs,
  config,
  lib,
  ...
}: let
  eza_opts = lib.strings.concatStringsSep " " config.programs.eza.extraOptions;
  fd_opts = lib.strings.concatStringsSep " " ["--hidden"];
  delta_opts = lib.strings.concatStringsSep " " ["--paging=never"];
  inherit (lib) mkIf;
  sources = pkgs.callPackage ../../../pkgs/_sources/generated.nix {};
in {
  programs.fzf = {
    enable = true;
    package = pkgs.fzf;

    enableFishIntegration = false;
    enableZshIntegration = false;
    enableBashIntegration = false;
    # 26.05 fzf (Intel Macs) is < 0.73, which HM requires for nushell integration
    enableNushellIntegration = mkIf (lib.versionOlder config.programs.fzf.package.version "0.73.0") false;

    defaultCommand = "${pkgs.fd}/bin/fd ${fd_opts}";

    defaultOptions = [
      "--multi"
      "--cycle"
      "--border"
      "--height=30%"
      "--layout=reverse"
      "--info=inline"
      "--bind='right:select'"
      "--bind='left:deselect'"
      "--bind='tab:down'"
      "--bind='btab:up'"
      "--no-scrollbar"
      "--marker='*'"
      "--preview-window=wrap"
    ];
  };

  programs.fish = mkIf config.programs.fish.enable {
    plugins = [
      {
        name = "fzf";
        inherit (sources.fish-fzf) src;
      }
    ];

    interactiveShellInit = ''
      ## PatrickF1/fzf.fish plugin
      fzf_configure_bindings --variables=\ev --processes=\ep --git_status=\es --git_log=\el --history=\er --directory=\ef
      set -gx fzf_fd_opts ${fd_opts}
      set -gx fzf_preview_dir_cmd ${pkgs.eza}/bin/eza ${eza_opts}
      set -gx fzf_preview_file_cmd ${pkgs.bat}/bin/bat
      set -gx fzf_diff_highlighter ${pkgs.delta}/bin/delta ${delta_opts}
    '';
  };
}
