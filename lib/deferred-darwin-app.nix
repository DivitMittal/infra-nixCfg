# Creates a lightweight macOS .app stub (plus optional CLI shims in $out/bin)
# that realizes a pinned Nix package on first launch instead of retaining its
# closure in the Home Manager profile.
#
# Mirrors deferred-apps's package-mode strategy: `unsafeDiscardStringContext`
# records the exact pinned outPath/drvPath without creating a Nix dependency,
# so `nix-store -r` pulls the build from a substituter (or builds locally if the
# .drv exists) on first use.
{pkgs}: let
  inherit (pkgs) lib;

  mkRealizeHelper = {
    outPath,
    drvPath,
    displayName,
    interactiveAlerts ? true,
  }: ''
    export PATH="/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:''${HOME}/.nix-profile/bin:''${PATH}"
    OUT_PATH=${lib.escapeShellArg outPath}
    DRV_PATH=${lib.escapeShellArg drvPath}
    APP_NAME=${lib.escapeShellArg displayName}

    realize_pkg() {
      if [ -d "$OUT_PATH" ]; then
        return 0
      fi
      if command -v osascript >/dev/null 2>&1; then
        osascript -e "display notification \"Downloading ''${APP_NAME} from Nix store...\" with title \"Deferred App\"" >/dev/null 2>&1 || true
      fi
      if nix-store -r "$OUT_PATH" >/dev/null 2>&1; then
        return 0
      fi
      if [ -e "$DRV_PATH" ] && nix-store --realise "$DRV_PATH" >/dev/null 2>&1; then
        return 0
      fi
      msg="Failed to realize ''${APP_NAME} (''${OUT_PATH}). Ensure a Nix binary cache is reachable or rebuild the profile."
      echo "$msg" >&2
      ${lib.optionalString interactiveAlerts ''
      if command -v osascript >/dev/null 2>&1; then
        osascript -e "display alert \"Deferred App Error\" message \"''${msg}\" as critical" >/dev/null 2>&1 || true
      fi
    ''}
      exit 1
    }
  '';
in {
  mkDeferredDarwinApp = {
    package,
    appName,
    # Path to the .app bundle inside `package` (relative to $out).
    appRelPath ? "Applications/${appName}.app",
    # Optional attrset of { <binName> = "<relPath inside package>"; } to expose
    # deferred CLI shims in $out/bin alongside the .app stub.
    binLinks ? {},
    bundleId ? "org.nixos.deferred.${lib.strings.sanitizeDerivationName (lib.toLower appName)}",
    pname ? "deferred-${lib.strings.sanitizeDerivationName (lib.toLower appName)}",
  }: let
    outPath = builtins.unsafeDiscardStringContext package.outPath;
    drvPath = builtins.unsafeDiscardStringContext package.drvPath;
    version = package.version or "0";
    safeName = lib.strings.sanitizeDerivationName (lib.toLower appName);

    realizeHelper = mkRealizeHelper {
      inherit outPath drvPath;
      displayName = appName;
    };

    launcherFile = pkgs.writeText "deferred-${safeName}" ''
      #!/usr/bin/env bash
      set -euo pipefail
      ${realizeHelper}
      realize_pkg
      exec /usr/bin/open -a "$OUT_PATH/${appRelPath}" --args "$@"
    '';

    infoPlistFile = pkgs.writeText "deferred-${safeName}-Info.plist" ''
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
        <key>CFBundleDevelopmentRegion</key>
        <string>en</string>
        <key>CFBundleDisplayName</key>
        <string>${appName}</string>
        <key>CFBundleExecutable</key>
        <string>deferred-${safeName}</string>
        <key>CFBundleIdentifier</key>
        <string>${bundleId}</string>
        <key>CFBundleInfoDictionaryVersion</key>
        <string>6.0</string>
        <key>CFBundleName</key>
        <string>${appName}</string>
        <key>CFBundlePackageType</key>
        <string>APPL</string>
        <key>CFBundleShortVersionString</key>
        <string>${version}</string>
        <key>CFBundleVersion</key>
        <string>${version}</string>
      </dict>
      </plist>
    '';

    binInstallCommands = lib.concatStringsSep "\n" (
      lib.mapAttrsToList (
        binName: relPath: let
          binFile = pkgs.writeText "deferred-bin-${binName}" ''
            #!/usr/bin/env bash
            set -euo pipefail
            ${realizeHelper}
            realize_pkg
            exec "$OUT_PATH/${relPath}" "$@"
          '';
        in ''
          install -Dm755 ${binFile} "$out/bin/${binName}"
        ''
      )
      binLinks
    );
  in
    pkgs.runCommandLocal pname {
      meta = {
        description = "Deferred macOS launcher for ${appName}";
        platforms = lib.platforms.darwin;
      };
    } ''
      appDir="$out/Applications/${appName}.app"
      install -Dm644 ${infoPlistFile} "$appDir/Contents/Info.plist"
      install -Dm755 ${launcherFile} "$appDir/Contents/MacOS/deferred-${safeName}"
      ${binInstallCommands}
    '';

  mkDeferredDarwinBin = {
    package,
    binName ? package.meta.mainProgram or package.pname,
    relPath ? "bin/${binName}",
    pname ? "deferred-${lib.strings.sanitizeDerivationName binName}",
  }: let
    outPath = builtins.unsafeDiscardStringContext package.outPath;
    drvPath = builtins.unsafeDiscardStringContext package.drvPath;

    realizeHelper = mkRealizeHelper {
      inherit outPath drvPath;
      displayName = binName;
      interactiveAlerts = false;
    };

    binFile = pkgs.writeText "deferred-bin-${binName}" ''
      #!/usr/bin/env bash
      set -euo pipefail
      ${realizeHelper}
      realize_pkg
      exec "$OUT_PATH/${relPath}" "$@"
    '';
  in
    pkgs.runCommandLocal pname {
      meta = {
        description = "Deferred macOS launcher for ${binName}";
        platforms = lib.platforms.darwin;
        mainProgram = binName;
      };
    } ''
      install -Dm755 ${binFile} "$out/bin/${binName}"
    '';
}
