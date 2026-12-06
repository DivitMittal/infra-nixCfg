{pkgs}: let
  pilot = import ./pilot.nix;
  core = pkgs.fetchurl pilot.singBox;
  service = pkgs.replaceVars ./service.sh {
    # Token names below are rendered with replaceVars at build time.
    inherit (pilot) package;
    port = toString pilot.port;
  };
in
  pkgs.runCommand "m1-warp.zip" {nativeBuildInputs = [pkgs.gnutar pkgs.zip];} ''
    mkdir module
    tar xzf ${core} --strip-components=1 --wildcards -C module '*/sing-box'
    cp ${service} module/service.sh
    cp ${./module.prop} module/module.prop
    cp ${./customize.sh} module/customize.sh
    touch module/skip_mount
    chmod 0755 module/service.sh module/sing-box
    cd module
    touch -t 198001010000 module.prop customize.sh service.sh sing-box skip_mount
    zip -X "$TMPDIR/module.zip" module.prop customize.sh service.sh sing-box skip_mount
    cp "$TMPDIR/module.zip" "$out"
  ''
