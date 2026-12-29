{pkgs}: {
  # Import a generated manifest and package the asset for the Nix host platform.
  mkAquaBin = manifestPath: let
    manifest = builtins.fromJSON (builtins.readFile manifestPath);
    inherit (manifest) pname version platforms;
    system = pkgs.stdenv.hostPlatform.system;
    asset = platforms.${system} or (throw "aqua: ${pname} has no asset for ${system}");
    isRaw = asset.format == "raw";
    executable =
      if isRaw
      then null
      else asset.executable;
  in
    assert manifest.schemaVersion == 1 || throw "aqua: unsupported manifest schema";
    assert builtins.match "[a-zA-Z0-9][a-zA-Z0-9._-]*" pname != null || throw "aqua: invalid executable name";
    assert isRaw || asset.format == "tar.gz" || throw "aqua: unsupported asset format";
    assert isRaw
    || (builtins.match "[a-zA-Z0-9._-]+(/[a-zA-Z0-9._-]+)*" executable
      != null
      && !(builtins.any (part: part == "." || part == "..") (pkgs.lib.splitString "/" executable)))
    || throw "aqua: invalid archive executable path";
      pkgs.stdenvNoCC.mkDerivation {
        inherit pname version;
        src = pkgs.fetchurl {
          inherit (asset) url hash;
          name = "${pname}-asset" + pkgs.lib.optionalString (!isRaw) ".tar.gz";
        };

        dontUnpack = isRaw;
        sourceRoot = ".";
        dontConfigure = true;
        dontBuild = true;
        strictDeps = true;
        installPhase = ''
          runHook preInstall
          install -Dm755 ${
            if isRaw
            then ''"$src"''
            else pkgs.lib.escapeShellArg "./${executable}"
          } "$out/bin/${pname}"
          runHook postInstall
        '';

        meta = {
          mainProgram = pname;
          platforms = builtins.attrNames platforms;
        };
      };
}
