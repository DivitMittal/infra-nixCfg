{
  inputs,
  pkgs,
  config,
  lib,
  hostPlatform,
  ...
}: let
  # nix-index-database no longer publishes x86_64-darwin databases (L1);
  # there plain nix-index builds its own via `nix-index`.
  hasPrebuiltDb = hostPlatform.system != "x86_64-darwin";
in
  lib.optionalAttrs hasPrebuiltDb {
    programs.nix-index-database.comma.enable = true;
  }
  // {
    imports =
      lib.optional hasPrebuiltDb inputs.nix-index-database.homeModules.nix-index
      ++ [inputs.direnv-instant.homeModules.direnv-instant];

    home.packages =
      lib.optional (!hasPrebuiltDb) pkgs.comma
      ++ lib.attrsets.attrValues {
        inherit
          (pkgs)
          dix
          nurl
          nix-melt
          nix-tree
          cachix
          ;
        inherit (pkgs.custom) cade rom;
      };
    programs.nix-index = {
      enable = true;
      package = pkgs.nix-index;
      enableBashIntegration = true;
      enableZshIntegration = true;
      enableFishIntegration = true;
    };

    programs.nix-your-shell = {
      enable = true;
      package = pkgs.nix-your-shell;
      enableZshIntegration = true;
      enableFishIntegration = true;
      enableNushellIntegration = true;
    };

    programs.nix-init = {
      enable = true;
      package = pkgs.nix-init;
      settings = {
        maintainers = [config.hostSpec.handle];
        commit = true;
        nixpkgs = "<nixpkgs>";
      };
    };

    programs.nix-search-tv = {
      enable = true;
      package = pkgs.nix-search-tv;
      enableTelevisionIntegration = true;
    };

    programs.direnv = {
      enable = true;
      # Fix build failure: new nixpkgs passes -linkmode=external but CGO is disabled
      package = pkgs.direnv.overrideAttrs (old: {
        env = (old.env or {}) // {CGO_ENABLED = "1";};
      });
      enableBashIntegration = true;
      enableZshIntegration = true;
      enableFishIntegration = true;
      enableNushellIntegration = false;

      nix-direnv = {
        enable = true;
        package = pkgs.nix-direnv;
      };
    };

    programs.direnv-instant = {
      enable = false;
      enableBashIntegration = true;
      enableZshIntegration = true;
      enableFishIntegration = true;
      settings = {
        mux_delay = 10; # delay in seconds before starting the multiplexer
      };
    };

    ## documentation
    programs.man = {
      enable = true;
      package = pkgs.man;
      generateCaches = false; # Cache generation disabled to reduce rebuild time (used for whatis/apropos commands)
    };
    programs.info.enable = true;
    home.extraOutputsToInstall = ["info"]; # "doc" "devdoc"
  }
