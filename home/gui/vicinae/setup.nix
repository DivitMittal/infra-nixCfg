{
  config,
  pkgs,
  lib,
  inputs,
  hostPlatform,
  ...
}: let
  raycastExtensions = import ./_extensions.nix;

  # Reuse the "infra" Spotify Developer App from home/media/music/spotify/spotify_player.nix.
  # clientSecret is decrypted at runtime by agenix and rendered into a 0600
  # VICINAE_OVERRIDES file so it never enters the Nix store.
  spotifyClientId = "561a7e0b6be94efc8f25374180fbe62a";
  spotifyRedirectUri = "http://127.0.0.1:8989/login";
  spotifySecretFile = inputs.infra-nixCfg-secrets + "/secrets/media/spotify-client-secret.age";
  haveSpotifySecret = builtins.pathExists spotifySecretFile;
  spotifyOverridePath = "${config.xdg.configHome}/vicinae/spotify-secret.json";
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
        # Fetch at evaluation time: the lock file below is read during
        # evaluation, and pkgs.fetchFromGitHub would be a derivation for the
        # target system, which Linux CI can't build for Darwin hosts. Same
        # NAR hash, so the store path matches fetchFromGitHub's.
        builtins.fetchTree {
          type = "tarball";
          url = "https://github.com/${owner}/${repo}/archive/${rev}.tar.gz";
          narHash = hash;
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
        ++ lib.optionals hostPlatform.isDarwin (
          map mkStoreExtension raycastExtensions.storeExtensions
          ++ [inputs.audio-res-switcher.packages.${hostPlatform.system}.vicinae-extension]
        );
      # Written to nix.json and layered over the GUI's settings.json, so these
      # win over anything changed in the settings window. Still GUI/sqlite-only
      # (no declarative path in vicinae): quicklinks ("Shortcuts"), snippets,
      # and OAuth for the Google Calendar and Notion extensions.
      settings = lib.mkMerge [
        (builtins.removeAttrs config.shared.vicinae.settings ["font"])
        (lib.optionalAttrs hostPlatform.isDarwin {
          # No menu bar icon on macOS; Hyper+Space opens it.
          tray.enabled = false;
          # Hyper+p: search the frontmost app's menus. Vicinae registers this
          # command on macOS only.
          providers.core.entrypoints.search-menu-bar.shortcut = "control+super+alt+shift+p";
        })
        {
          # stylix sets sansSerif ("DejaVu Sans") and popups size (11); win over both.
          font.normal = {
            family = lib.mkForce config.shared.vicinae.settings.font.normal.family;
            size = lib.mkForce config.shared.vicinae.settings.font.normal.size;
          };

          # Extension provider ids are "@<package.json author>/<install directory>",
          # matched exactly; the directory is `name` in _extensions.nix. Only
          # built-ins use a bare id.
          # Hyper+a (same four modifiers as the toggle in common/shared/vicinae.nix): pick the audio output device.
          providers."@benvp/audio-device".entrypoints.set-output-device.shortcut = "control+super+alt+shift+a";

          # Type "bt" in root search to manage Bluetooth devices via Toothpick.
          providers."@VladCuciureanu/toothpick".entrypoints.manage-bluetooth-connections.alias = "bt";

          # Raycast script commands (same `@raycast.*` header format); they use
          # `open`/AppleScript, so macOS only.
          providers.scripts.preferences.customDirs = lib.optionals hostPlatform.isDarwin ["${./scripts}"];

          # Pre-fill the Spotify extension's Developer App credentials;
          # clientSecret is layered on via settingOverrides below.
          providers."@mattisssa/spotify-player".preferences = {
            clientId = spotifyClientId;
            redirectUri = spotifyRedirectUri;
          };
        }
      ];
      settingOverrides = lib.optional haveSpotifySecret spotifyOverridePath;
    }
    // lib.optionalAttrs hostPlatform.isLinux {
      systemd.enable = true;
    }
    // lib.optionalAttrs hostPlatform.isDarwin {
      launchd.enable = true;
    };

  age.secrets."spotify/client-secret" = lib.mkIf haveSpotifySecret {
    file = spotifySecretFile;
  };

  home.activation.vicinaeSpotifySecret = lib.mkIf haveSpotifySecret (
    lib.hm.dag.entryAfter
    (
      ["writeBoundary"]
      ++ lib.optional hostPlatform.isDarwin "setupLaunchAgents"
      ++ lib.optional hostPlatform.isLinux "reloadSystemd"
    )
    ''
      secret_path=${lib.escapeShellArg config.age.secrets."spotify/client-secret".path}
      out_path=${lib.escapeShellArg spotifyOverridePath}

      # On macOS activate-agenix runs asynchronously via launchd; wait briefly on first activation.
      i=0
      while [ ! -r "$secret_path" ] && [ "$i" -lt 10 ]; do
        sleep 0.2
        i=$((i + 1))
      done

      if [ -r "$secret_path" ]; then
        if [ -s "$secret_path" ]; then
          mkdir -p "$(dirname "$out_path")"
          (
            umask 077
            tmp="$(mktemp "$(dirname "$out_path")/.spotify-secret.XXXXXX")"
            trap 'rm -f "$tmp"' EXIT
            ${lib.getExe pkgs.jq} -n \
              --arg clientId ${lib.escapeShellArg spotifyClientId} \
              --rawfile clientSecret "$secret_path" \
              --arg redirectUri ${lib.escapeShellArg spotifyRedirectUri} \
              '{
                providers: {
                  "@mattisssa/spotify-player": {
                    preferences: {
                      clientId: $clientId,
                      clientSecret: ($clientSecret | gsub("[\r\n]+$"; "")),
                      redirectUri: $redirectUri
                    }
                  }
                }
              }' > "$tmp"
            chmod 600 "$tmp"
            mv -f "$tmp" "$out_path"
            trap - EXIT
          )
        fi
      fi
    ''
  );

  # Upstream downloads a pinned Node runtime for extensions, but on macOS it
  # always fetches darwin-arm64 ("we only support apple silicon macs"), so on
  # Intel (L1) the extension manager dies with "Bad CPU type in executable".
  # VICINAE_NODE_BIN overrides that download with a native node.
  launchd.agents.vicinae.config.EnvironmentVariables = lib.mkIf (hostPlatform.isDarwin && hostPlatform.isx86_64) {
    VICINAE_NODE_BIN = lib.getExe pkgs.nodejs_22;
  };
}
