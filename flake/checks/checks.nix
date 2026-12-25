{inputs, ...}: {
  imports = [inputs.git-hooks.flakeModule];

  perSystem = {pkgs, ...}: {
    pre-commit = {
      check.enable = true;

      settings = {
        enable = true;
        package = pkgs.prek;
        gitPackage = pkgs.gitFull;
        src = ../../.;
        excludes = ["flake.lock"];
        default_stages = ["pre-commit"];
        hooks = {
          ## Formatting
          treefmt.enable = true;
          trim-trailing-whitespace = {
            enable = true;
            # A blank context line in a patch is a single space; trimming it corrupts the patch.
            excludes = ["\\.patch$"];
          };
          mixed-line-endings.enable = false;

          check-added-large-files = {
            enable = true;
            excludes = [
              ## Images
              "\\.png"
              "\\.jpg"
              "\\.jpeg"
              "\\.svg"
              "\\.gif"
            ];
          };
          check-case-conflicts.enable = true;
          check-executables-have-shebangs.enable = true;
          check-shebang-scripts-are-executable.enable = true;

          fix-byte-order-marker.enable = true;
          check-merge-conflicts.enable = true;
          detect-private-keys.enable = true;
        };
      };
    };
  };
}
