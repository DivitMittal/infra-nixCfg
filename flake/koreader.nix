# Shared-storage KOReader configuration is separate from nix-android's APK state.
_: {
  perSystem = {pkgs, ...}: let
    b1 = ../hosts/android/B1/koreader;
    m1 = ../hosts/android/M1/koreader;
    mkBundle = host: source: plugins: let
      pins = builtins.fromJSON (builtins.readFile (source + /sources.json));
      installPlugin = name: let
        archive = pkgs.fetchurl {inherit (pins.${name}) url sha256;};
      in ''
        unzip -q ${archive} -d "$out/plugins"
        test -f "$out/plugins/${name}.koplugin/main.lua"
      '';
    in
      pkgs.runCommand "${host}-koreader-${pins.koreaderVersion}" {
        nativeBuildInputs = [pkgs.unzip pkgs.coreutils];
      } ''
        mkdir -p "$out/plugins"
        ${pkgs.lib.concatMapStringsSep "\n" installPlugin plugins}
        cp -R ${source + /payload}/. "$out/"
        chmod -R u+w "$out"
        cd "$out"
        find patches settings news plugins -type f -print0 \
          | sort -z | xargs -0 sha256sum > .${host}-manifest.sha256
      '';
  in {
    packages.b1-koreader = mkBundle "b1" b1 ["koassistant" "zenos"];
    packages.m1-koreader = mkBundle "m1" m1 ["koassistant" "fastreader"];

    checks.b1-koreader =
      pkgs.runCommand "b1-koreader-tests" {
        nativeBuildInputs = [pkgs.luajit pkgs.python3];
      } ''
        luajit ${b1 + /test_config.lua} ${b1 + /payload}
        python3 -B -m unittest discover -s ${b1} -p test_deploy.py
        touch "$out"
      '';
    checks.m1-koreader =
      pkgs.runCommand "m1-koreader-tests" {
        nativeBuildInputs = [pkgs.luajit pkgs.coreutils];
      } ''
        luajit ${m1 + /test_config.lua} ${m1 + /payload}
        cd ${mkBundle "m1" m1 ["koassistant" "fastreader"]}
        sha256sum -c .m1-manifest.sha256
        touch "$out"
      '';
  };
}
