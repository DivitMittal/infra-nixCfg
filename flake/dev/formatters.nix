{inputs, ...}: {
  imports = [inputs.treefmt-nix.flakeModule];

  perSystem = {pkgs, ...}: {
    treefmt = {
      projectRootFile = "flake.nix";
      settings.global = {
        excludes = [
          ".github/*"
          # Vendored. tack 2.0.0 plus upstream d789701, without which flakes that
          # follow their own inputs recurse forever. Refresh it after 2.0.0 with
          # `tack init --resolver`.
          ".tack/default.nix"
        ];
      };

      flakeCheck = false; # handled via pre-commit

      programs = {
        #typos.enable = true;
        ## Nix
        alejandra.enable = true;
        deadnix.enable = true;
        statix.enable = true;
        ## js & markdown
        prettier = {
          enable = true;
          package = pkgs.prettier;
        };
        ## Shell-scripts
        shfmt.enable = true;
      };
    };
  };
}
