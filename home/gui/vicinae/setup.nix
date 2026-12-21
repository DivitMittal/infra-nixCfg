{
  pkgs,
  lib,
  inputs,
  hostPlatform,
  ...
}: let
  raycastExtensions = import ./_extensions.nix;
  # Not inputs.vicinae.lib.<system>: that's built on vicinae's pinned nixpkgs,
  # which throws on x86_64-darwin. Same derivation, our pkgs.
  mkRayCastExtension = pkgs.callPackage "${inputs.vicinae}/nix/mkRayCastExtension.nix" {};

  # Older API tarballs contain only a downloader in bin/ray, which curls the
  # real CLI into bin/<dir>/ray at build time; the sandbox has no network.
  # Pin each CLI as a fixed-output fetch instead, keyed by the directory the
  # downloader uses: linux, x86 (Intel macOS) or arm64 (Apple silicon).
  legacyCliHashes = {
    linux = {
      "1.39.0" = "sha256-7TUjuicfSRvPpcHwgyCQ2lO2eRX7VSpxF+oS8ZEPF3I=";
      "1.46.0" = "sha256-gBhzA5gN7gRbOzWYGZM1eU829W7oQUk6PIHKFB3g7ho=";
      "1.47.3" = "sha256-oJwgzYXpfr6Zr1fYdbbO4aVimUR+sqpIJG/ZMpZNPGg=";
      "1.80.0" = "sha256-lVkAElCQH1RSsZN+yLPyEjjOGILhrem+IL1KW6kyC7s=";
    };
    x86 = {
      "1.39.0" = "sha256-eybncsn/jIhQYDHFz4SKT7SNG6eZVSq16oSriaX2BHY=";
      "1.46.0" = "sha256-hv9hiSks8lPp2JaF78khusvTDVZl+hL4aeV9qLFA7eQ=";
      "1.47.3" = "sha256-ItUS75BhpdV9RwF7vyVa9dz1AmFSBHg2uRz4+r0+Wss=";
      "1.80.0" = "sha256-zQsTHLjJlBm7R8Y19ktTaW01DEWnAghCPVM4uzVnKgc=";
    };
    arm64 = {
      "1.39.0" = "sha256-Ow9zH5QlXK2W2NOsv00GqJs6Y+X9YeYMhCTXPVwjODw=";
      "1.46.0" = "sha256-5fZxhtuQAq02awkfh8EpZhL7F7IW5rc60YysgtKYoy8=";
      "1.47.3" = "sha256-QVM3F2aYNcCYN4Y5f3NKyIJK3d619nCz8cidkLR5DZI=";
      "1.80.0" = "sha256-lkjHnpluadt5r/h+Xr5NWJlABdqpCeP7jXY1WQy0PMw=";
    };
  };
  cliDir =
    if hostPlatform.isLinux
    then "linux"
    else if hostPlatform.isAarch64
    then "arm64"
    else "x86";

  # Always fetch the source ourselves (rather than letting mkRayCastExtension's
  # default fetchFromGitHub run) since `name` (the extension's package.json
  # name, which vicinae loads it under) doesn't always match its
  # raycast/extensions checkout folder — see _extensions.nix.
  mkExtension = {
    name,
    folder ? name,
    owner ? null,
    repo ? null,
    rev ? raycastExtensions.rev,
    hash,
  }: let
    src =
      if owner != null
      then
        pkgs.fetchFromGitHub {
          inherit owner repo rev hash;
        }
      else
        pkgs.fetchFromGitHub {
          owner = "raycast";
          repo = "extensions";
          inherit rev hash;
          sparseCheckout = ["/extensions/${folder}"];
        }
        + "/extensions/${folder}";
    lock = builtins.fromJSON (builtins.readFile (src + "/package-lock.json"));
    apiVersion = lock.packages."node_modules/@raycast/api".version;
    hasLegacyCli = builtins.hasAttr apiVersion (legacyCliHashes.${cliDir} or {});
    legacyCli = pkgs.fetchurl {
      url = "https://cli.raycast.com/${apiVersion}/${cliDir}/ray";
      hash = legacyCliHashes.${cliDir}.${apiVersion};
    };
  in
    mkRayCastExtension ({
        inherit name src;
        # `ray build` otherwise pings its update-check/telemetry endpoints,
        # which just hang (retrying) since the build sandbox has no network.
        env =
          {
            CI = "true";
            NO_UPDATE_NOTIFIER = "1";
            RAYCAST_DISABLE_TELEMETRY = "1";
            DO_NOT_TRACK = "1";
          }
          // lib.optionalAttrs (name == "stock-tracker") {
            # react-devtools brings Electron for its standalone developer UI;
            # stock commands and `ray build` only need Node and esbuild.
            ELECTRON_SKIP_BINARY_DOWNLOAD = "1";
          };
      }
      # Upstream publishes the Linux CLI for x86_64 only.
      // lib.optionalAttrs (hasLegacyCli && (hostPlatform.isDarwin || hostPlatform.isx86_64)) {
        # Replace the downloader with the CLI itself rather than placing the
        # CLI beside it: API 1.39.0's wrapper also runs `file /usr/local`,
        # whose output would precede everything the CLI prints.
        preBuild = ''
          install -m755 ${legacyCli} node_modules/@raycast/api/bin/ray
          test "$(node_modules/.bin/ray version)" = ${lib.escapeShellArg apiVersion}
        '';
      });

  # Prebuilt Raycast store release, for Swift-backed extensions that can't be
  # built from source in the sandbox (see _extensions.nix). The store API
  # hands out a short-lived signed URL, so resolve it inside a fixed-output
  # derivation: the content hash pins the release, network is allowed.
  mkStoreExtension = {
    author,
    name,
    hash,
  }:
    pkgs.stdenvNoCC.mkDerivation {
      inherit name;
      nativeBuildInputs = [pkgs.curl pkgs.jq pkgs.unzip pkgs.cacert];
      outputHashMode = "recursive";
      outputHashAlgo = "sha256";
      outputHash = hash;
      SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
      dontUnpack = true;
      buildPhase = ''
        url=$(curl -fsSL https://backend.raycast.com/api/v1/extensions/${author}/${name} | jq -r .download_url)
        curl -fsSL -o ext.zip "$url"
        unzip -q ext.zip
        cp -r ${name} $out
      '';
      dontInstall = true;
      dontFixup = true;
    };
in {
  imports = [inputs.vicinae.homeManagerModules.default];

  shared.vicinae.fontSize =
    if hostPlatform.isDarwin
    then 15
    else 13;

  programs.vicinae =
    {
      enable = true;
      package = pkgs.vicinae;
      extensions =
        map mkExtension raycastExtensions.extensions
        ++ lib.optionals hostPlatform.isDarwin (map mkStoreExtension raycastExtensions.storeExtensions);
      # Written to nix.json and layered over the GUI's settings.json, so these
      # win over anything changed in the settings window. Still GUI/sqlite-only
      # (no declarative path in vicinae): quicklinks ("Shortcuts"), snippets,
      # and OAuth for the Google Calendar and Notion extensions.
      settings = lib.mkMerge [
        (builtins.removeAttrs config.shared.vicinae.settings ["font"])
        {
          # stylix sets sansSerif ("DejaVu Sans") and popups size (11); win over both.
          font.normal = {
            family = lib.mkForce config.shared.vicinae.settings.font.normal.family;
            size = lib.mkForce config.shared.vicinae.settings.font.normal.size;
          };

          # Hyper+a (same four modifiers as the toggle in common/shared/vicinae.nix): pick the audio output device. Provider id is
          # the extension's package.json name (see _extensions.nix).
          providers.audio-device.entrypoints.set-output-device.shortcut = "control+super+alt+shift+a";

          # Type "bt" in root search to manage Bluetooth devices via Toothpick.
          providers.toothpick.entrypoints.manage-bluetooth-connections.alias = "bt";

          # Raycast script commands (same `@raycast.*` header format); they use
          # `open`/AppleScript, so macOS only.
          providers.scripts.preferences.customDirs = lib.optionals hostPlatform.isDarwin ["${./scripts}"];
        }
      ];
    }
    // lib.optionalAttrs hostPlatform.isLinux {
      systemd.enable = true;
    }
    // lib.optionalAttrs hostPlatform.isDarwin {
      launchd.enable = true;
    };

  # Upstream downloads a pinned Node runtime for extensions, but on macOS it
  # always fetches darwin-arm64 ("we only support apple silicon macs"), so on
  # Intel (L1) the extension manager dies with "Bad CPU type in executable".
  # VICINAE_NODE_BIN overrides that download with a native node.
  launchd.agents.vicinae.config.EnvironmentVariables = lib.mkIf (hostPlatform.isDarwin && hostPlatform.isx86_64) {
    VICINAE_NODE_BIN = lib.getExe pkgs.nodejs_22;
  };
}
