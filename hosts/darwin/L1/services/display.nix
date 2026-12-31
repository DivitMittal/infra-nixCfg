## Declarative display layout and HDMI EDID override for L1.
##
## Installs the 128-byte EDID + scale-resolutions override for the MagicRaven
## 14" 2K (2160x1440, 3:2) panel behind the 4Kx2K HDMI switch (RGT 48f4:5211),
## and configures a login agent + `display-apply` CLI with portrait/landscape
## presets running 1x (scaling:off) and 24-bit color (color_depth:4) for lower
## WindowServer/GPU load.
##
## Usage:
##   display-apply            # default: portrait
##   display-apply portrait   # external 1440x2160 @ 90° (left of built-in)
##   display-apply landscape  # external 2160x1440 @ 0°  (left of built-in)
##   display-apply builtin    # built-in 2304x1440 @ 0°, externals left as they are
##
## With the lid closed the external becomes the main display at (0,0).
##
## ASL1 imports this directory too; gated to L1.
{
  config,
  lib,
  pkgs,
  ...
}: let
  displayplacer = lib.getExe pkgs.customDarwin.displayplacer;

  overrideSrc = ./display-48f4-5211.plist;
  overrideDir = "/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-48f4";
  overrideDst = "${overrideDir}/DisplayProductID-5211";
  windowserverPlist = "/Library/Preferences/com.apple.windowserver";

  builtinId = "D8A61798-531D-3C91-50E1-76BC3F014CBF";
  hdmiId = "198B3454-1DE8-9A1D-70F2-64F61E7228AB";
  usbcId = "6E11D072-88AF-7B9B-836E-ED192AC722D2";

  builtinArg = "id:${builtinId} res:2304x1440 color_depth:4 enabled:true scaling:off origin:(0,0) degree:0";

  hdmiPortraitArg = "id:${hdmiId} res:1440x2160 color_depth:4 enabled:true scaling:off origin:(-1440,0) degree:90";
  hdmiPortraitRetrainArg = "id:${hdmiId} res:1080x1920 color_depth:4 enabled:true scaling:off origin:(-1080,0) degree:90";
  usbcPortraitArg = "id:${usbcId} res:1440x2160 hz:60 color_depth:4 enabled:true scaling:off origin:(-1440,0) degree:90";

  hdmiLandscapeArg = "id:${hdmiId} res:2160x1440 color_depth:4 enabled:true scaling:off origin:(-2160,0) degree:0";
  hdmiLandscapeRetrainArg = "id:${hdmiId} res:1920x1080 color_depth:4 enabled:true scaling:off origin:(-1920,0) degree:0";
  usbcLandscapeArg = "id:${usbcId} res:2160x1440 hz:60 color_depth:4 enabled:true scaling:off origin:(-2160,0) degree:0";

  displayApply = pkgs.writeShellScriptBin "display-apply" ''
    set -euo pipefail

    preset="''${1:-portrait}"
    case "$preset" in
      portrait)
        hdmi_arg="${hdmiPortraitArg}"
        hdmi_retrain_arg="${hdmiPortraitRetrainArg}"
        usbc_arg="${usbcPortraitArg}"
        ;;
      landscape)
        hdmi_arg="${hdmiLandscapeArg}"
        hdmi_retrain_arg="${hdmiLandscapeRetrainArg}"
        usbc_arg="${usbcLandscapeArg}"
        ;;
      builtin)
        ;;
      -h | --help)
        echo "Usage: display-apply [portrait|landscape|builtin]"
        exit 0
        ;;
      *)
        echo "display-apply: unknown preset '$preset' (expected portrait, landscape, or builtin)" >&2
        exit 2
        ;;
    esac

    list="$(${displayplacer} list 2>/dev/null || true)"
    if [[ -z "$list" ]]; then
      echo "display-apply: no active display session; skipping." >&2
      exit 0
    fi

    has() { [[ "$list" == *"Persistent screen id: $1"* ]]; }

    # displayplacer fails on ids that aren't connected, so with the lid closed
    # leave the built-in out and make the external the main display.
    apply_external() {
      if has "${builtinId}"; then
        ${displayplacer} "${builtinArg}" "$1"
      else
        ${displayplacer} "''${1/origin:\(*\)/origin:(0,0)}"
      fi
    }

    if [[ "$preset" != "builtin" ]]; then
      if has "${hdmiId}"; then
        # Switching directly from scaling:on -> scaling:off through the 4Kx2K HDMI
        # switch can blank the display; hop via 1080p to force link retraining.
        if [[ "$list" =~ id:${hdmiId}\ [^\"]*scaling:on ]]; then
          apply_external "$hdmi_retrain_arg"
          /bin/sleep 1
        fi
        apply_external "$hdmi_arg"
        exit
      fi

      if has "${usbcId}"; then
        apply_external "$usbc_arg"
        exit
      fi
    fi

    if has "${builtinId}"; then
      exec ${displayplacer} "${builtinArg}"
    fi

    echo "display-apply: no known L1 display IDs found; skipping." >&2
  '';
in {
  config = lib.mkIf (config.hostSpec.hostName == "L1") {
    environment.systemPackages = [displayApply];

    # Keep the MagicRaven HDMI EDID + HiDPI override declarative.
    # Reloading changes requires unplug/replug of the HDMI adapter or a reboot.
    system.activationScripts.postActivation.text = lib.mkAfter ''
      if ! /usr/bin/cmp -s ${overrideSrc} ${overrideDst}; then
        echo ">> display: installing HDMI EDID override for 48f4:5211..."
        { /bin/mkdir -p ${overrideDir} && /usr/bin/install -m 644 ${overrideSrc} ${overrideDst}; } \
          || echo "   warning: could not install ${overrideDst}" >&2
      fi
      # Repair preference drift or a failed write even when the EDID is unchanged.
      if [[ "$(/usr/bin/defaults read ${windowserverPlist} DisplayResolutionEnabled 2>/dev/null || true)" != 1 ]]; then
        /usr/bin/defaults write ${windowserverPlist} DisplayResolutionEnabled -bool YES \
          || echo "   warning: could not enable DisplayResolutionEnabled" >&2
      fi
    '';

    # One-shot per-login layout apply (no KeepAlive so launchd never respawns it).
    launchd.user.agents.displayplacer.serviceConfig = {
      ProgramArguments = [(lib.getExe displayApply) "portrait"];
      LimitLoadToSessionType = "Aqua";
      RunAtLoad = true;
      StandardErrorPath = "/tmp/display-apply.err.log";
    };
  };
}
