{
  pkgs,
  lib,
  config,
  inputs,
  hostPlatform,
  ...
}: {
  home.packages = lib.attrsets.attrValues {
    # uutils-sed (system sed) breaks on GNU `sed -i 's/..//' file`; pin gnused
    ipfetch = pkgs.symlinkJoin {
      name = "ipfetch";
      paths = [pkgs.ipfetch];
      nativeBuildInputs = [pkgs.makeWrapper];
      postBuild = ''
        wrapProgram $out/bin/ipfetch --prefix PATH : ${lib.makeBinPath [pkgs.gnused]}
      '';
    };
    inherit (inputs.nixpkgs-2505.legacyPackages.${hostPlatform.system}) cpufetch;
    ghfetch = pkgs.writeShellScriptBin "ghfetch" ''
      ${pkgs.ghfetch}/bin/ghfetch --color magenta --access-token=$(cat ${config.age.secrets."github/general.txt".path}) --user ${config.hostSpec.handle}
    '';
  };
}
