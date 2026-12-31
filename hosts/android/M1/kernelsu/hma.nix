# HMA-OSS (Hide My Applist) config, rendered to /data/misc/hide_my_applist_*/config.json
# by `m1-ksu apply`. Every top-level key is enforced, and `scope` entries not listed here
# are removed. The HMA service watches the file and reloads it live.
#
# Managed here, not in the app. Data lives in ./hma/:
#   hidden-apps.json      apps hidden from targets
#   visible-apps.json     the only apps a whitelist-mode target may see
#   spoofed-settings.json Settings values targets read (adb/developer options off, ...)
#   reset-android-id.json debug-only android_id override
#   apps.json             target apps, grouped by the profile they use
#
# The lists were seeded from the imported "Meow v10.1" preset and are ours now: edit them
# freely. To add an app, put its package in the right profile in apps.json, or in
# `overrides` below when it needs something a profile doesn't give.
#
# HMA built-in presets: root_apps, xposed, sus_apps, detector_apps, custom_rom,
# shizuku_dhizuku, accessibility_apps. Settings presets: accessibility, dev_options,
# input_method.
{lib}: let
  hidden = "Hidden apps";
  visible = "Visible apps";
  spoofed = "Spoofed settings";
  resetId = "Reset Android ID (debug only)";

  allPresets = ["accessibility_apps" "custom_rom" "detector_apps" "root_apps" "shizuku_dhizuku" "sus_apps" "xposed"];

  # What every profile starts from: all presets, the hidden-apps list, spoofed settings.
  base = {
    applyPresets = allPresets;
    applySettingTemplates = [spoofed];
    applySettingsPresets = ["accessibility" "dev_options" "input_method"];
    applyTemplates = [hidden];
    excludeSystemApps = true;
    excludeTargetInstallationSource = false;
    excludeVoldIsolation = false;
    extraAppList = [];
    extraOppositeAppList = [];
    extraSettings.settingsList = [];
    hideInstallationSource = true;
    hideSystemInstallationSource = true;
    invertActivityLaunchProtection = true;
    # Restricted zygote gid 1032 (as configured on the device).
    restrictedZygotePermissions = [1032];
    useWhitelist = false;
  };

  profiles = {
    # Everything hidden. Also the default for apps HMA sees for the first time.
    all = base;
    # Banking, payments, detectors: accessibility apps stay visible (autofill/password
    # managers keep working).
    noAccessibility = base // {applyPresets = lib.remove "accessibility_apps" allPresets;};
    # Apps that break or don't care about custom-ROM hiding.
    noCustomRom = base // {applyPresets = lib.remove "custom_rom" allPresets;};
    # Detector/test apps: presets only, no hidden-apps list or spoofed settings.
    detector =
      base
      // {
        applyPresets = lib.remove "custom_rom" allPresets;
        applyTemplates = [];
        applySettingTemplates = [];
      };
    # Only the hidden-apps list (system apps included), no presets.
    listOnly =
      base
      // {
        applyPresets = [];
        applySettingsPresets = [];
        excludeSystemApps = false;
        restrictedZygotePermissions = [];
      };
    # Whitelist mode: the app sees only visible-apps.json.
    whitelist =
      base
      // {
        applyTemplates = [visible];
        useWhitelist = true;
        restrictedZygotePermissions = [];
      };
  };

  # Per-app deviations, applied on top of the named profile.
  overrides = {
    "com.whatsapp" = {
      profile = "all";
      applySettingsPresets = [];
    };
    "com.jpl.jiomart" = {
      profile = "all";
      applySettingsPresets = [];
      hideInstallationSource = false;
      hideSystemInstallationSource = false;
      restrictedZygotePermissions = [];
    };
    "org.thunderdog.challegram" = {
      profile = "all";
      hideInstallationSource = false;
      hideSystemInstallationSource = false;
      restrictedZygotePermissions = [];
    };
    "ru.vd171.vdinfos" = {
      profile = "all";
      applySettingTemplates = [resetId spoofed];
    };
    "com.ubercab.driver" = {
      profile = "noAccessibility";
      invertActivityLaunchProtection = false;
      restrictedZygotePermissions = [];
    };
    "com.eltavine.duckdetector" = {
      profile = "noAccessibility";
      restrictedZygotePermissions = [1032 3009];
    };
    "com.vnptit.vnpt_kyso_v2" = {
      profile = "listOnly";
      excludeTargetInstallationSource = true;
    };
    "com.meowna" = {
      profile = "listOnly";
      applyTemplates = [];
      excludeSystemApps = true;
      excludeTargetInstallationSource = true;
    };
    # Open-source scanners don't check for root; hidden-apps.json hides
    # com.android.cameraextensions, which hangs CameraX (ui-cameraview) on a black
    # screen for ~60s (ossappscollective/OSS-DocumentScanner#897).
    "com.akylas.documentscanner" = {
      profile = "listOnly";
      applyTemplates = [];
      applySettingTemplates = [];
      excludeSystemApps = true;
      hideInstallationSource = false;
      hideSystemInstallationSource = false;
      invertActivityLaunchProtection = false;
    };
    "com.akylas.cardwallet" = {
      profile = "listOnly";
      applyTemplates = [];
      applySettingTemplates = [];
      excludeSystemApps = true;
      hideInstallationSource = false;
      hideSystemInstallationSource = false;
      invertActivityLaunchProtection = false;
    };
  };

  apps = lib.importJSON ./hma/apps.json;

  # Our own root/Xposed footprint, always hidden on top of hidden-apps.json, so a new
  # root grant or Vector module is hidden from banking/UPI apps without touching the list.
  ownFootprint =
    import ./root.nix
    ++ builtins.attrNames (import ../vector/scopes.nix)
    ++ [
      # Root, Xposed and hiding managers.
      "com.rifsxd.ksunext"
      "me.weishu.kernelsu"
      "org.lsposed.manager"
      "org.matrix.vector"
      "org.frknkrc44.hma_oss"
      "com.tsng.hidemyapplist"
      "io.github.a13e300.ksuwebui"
      "moe.shizuku.privileged.api"
      "com.termux.launcher.nix.api"
      "com.termux.launcher.nix.boot"
      "com.termux.launcher.nix.styling"
    ];
  scope =
    lib.concatMapAttrs (p: pkgs: lib.genAttrs pkgs (_: profiles.${p})) apps
    // lib.mapAttrs (_: o: profiles.${o.profile} // removeAttrs o ["profile"]) overrides;
in {
  altAppDataIsolation = false;
  altVoldAppDataIsolation = false;
  defaultConfig = profiles.all;
  detailLog = false;
  disableActivityLaunchProtection = false;
  disabledHooks = [];
  errorOnlyLog = true;
  forceMountData = true;
  ignoredPackagesForPresets = [];
  maxLogSize = 256;
  skipSystemAppDataIsolation = true;
  inherit scope;
  templates = {
    ${hidden} = {
      isWhitelist = false;
      appList = lib.unique (lib.importJSON ./hma/hidden-apps.json ++ ownFootprint);
    };
    ${visible} = {
      isWhitelist = true;
      appList = lib.importJSON ./hma/visible-apps.json;
    };
  };
  settingsTemplates = {
    ${spoofed}.settingsList = lib.importJSON ./hma/spoofed-settings.json;
    ${resetId}.settingsList = lib.importJSON ./hma/reset-android-id.json;
  };
}
