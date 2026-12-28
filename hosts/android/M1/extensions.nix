# M1 extensions beyond nix-android's adb-shell surface: shared feature modules
# from nix-android-extensions (KernelSU included) plus M1-only tools (AERA recovery, per-app exits, NFC).
{
  config,
  lib,
  pkgs,
  flake,
  ...
}: let
  kernelsu = ./kernelsu;
  json = name: value: pkgs.writeText name (builtins.toJSON value);
  aeraTheme = json "m1-aera-theme.json" (import ./recovery/theme.nix);
  keyboardShared = config.extensions.shared.keyboard;
  sharedLib = config.extensions.shared.lib;
  nfcHosts = builtins.fromJSON (builtins.readFile ./nfc/hosts.json);
  identity = {
    "ro.product.model" = "CPH2767";
    "ro.product.device" = "OP612DL1";
  };
  # Polyphia - Playing God. Not redistributable, so pinned by hash only:
  # `nix-store --add-fixed sha256 playing-god.flac` once per controller.
  playingGod = pkgs.requireFile {
    name = "playing-god.flac";
    hash = "sha256-rlUV4kma0kmyBu5YFVCGOBrphVv5INJpJezxjhlf2QE=";
    message = "Add Polyphia - Playing God (FLAC) with: nix-store --add-fixed sha256 playing-god.flac";
  };
in {
  extensions = {
    # Every reconciler that touches the phone checks these first.
    inherit identity;

    # Morphe is off for M1: NexFusion below patches the same apps at runtime
    # through Vector, with the official installs left untouched. No apps are
    # declared, so the next `nix run .#m1-morphe -- --serial SERIAL apply`
    # unmounts every patched base.apk and keeps the stock installs. After that
    # run, set `enable = false`. morphe.nix keeps the pinned stock versions,
    # which the morphe-nexfusion bundle targets.
    morphe = (import ./morphe.nix {inherit pkgs;}) // {apps = {};};

    # NexFusion patch sources and switches (`nix run .#m1-nexfusion -- --serial SERIAL plan|apply`).
    # The bundle comes from DivitMittal/morphe-nexfusion (renamed from m1-nexfusion
    # in forge-tofu), built from hxreborn/morphe-patches for the apps in morphe.nix.
    # `version` makes apply fail until that release is installed in NexFusion's Patches tab.
    nexfusion = {
      enable = true;
      sources.morphe-nexfusion = {
        url = "DivitMittal/morphe-nexfusion";
        version = "1.107.0";
      };
    };

    # KernelSU modules and root-side settings (`nix run .#m1-ksu -- --serial SERIAL plan|apply`).
    kernelsu = {
      enable = true;
      # Every module is fetched into the store by hash; `enable` defaults to true.
      # `absent = true` stages an uninstall instead of fetching an archive.
      modules =
        import (kernelsu + /modules.nix)
        // {
          m1_exit.archive = import (kernelsu + /exit) {inherit pkgs;};
          # Replaced by m1_exit (sing-box TUN instead of hand-written iptables).
          m1_warp.absent = true;
        };
      shellscaled = import (kernelsu + /tailscale.nix);
      rootGrants = import (kernelsu + /root.nix);
      detach = import (kernelsu + /zygisk-detach.nix);
      hiding = import (kernelsu + /hiding.nix);
      duckusb = import (kernelsu + /duckusb.nix);
      hma = import (kernelsu + /hma.nix) {inherit lib;};
      appNuker = import (kernelsu + /nuke.nix);
      vectorScopes = import ./vector/scopes.nix;
      uninstall = import (kernelsu + /uninstall.nix);
      disable = import (kernelsu + /disable.nix);
      appNukerWhiteouts = import (kernelsu + /whiteouts.nix);
    };

    # `nix run .#m1-sounds -- --serial SERIAL plan|apply`
    sounds = {
      enable = true;
      ringtone = {
        source = playingGod;
        name = "Playing God";
      };
      # A lone mid-song hit at 2:28: sharp attack, decays within ~0.4s.
      notification = {
        source = playingGod;
        name = "Playing God (hit)";
        start = 147.85;
        duration = 0.9;
        fadeOut = 0.35;
      };
      # ColorOS reads its own keys too; leave the oplus SMS sound alone.
      ringtoneKeys = ["ringtone" "ringtone_sim2" "oplus_customize_default_ringtone" "oplus_customize_default_ringtone_sim2"];
      # Shared CC0-1.0 chiptune zip tone (from Cucuto's demo pack) for all AI agent apps.
      # Applied by `nix run .#m1-app-sounds -- --serial SERIAL plan|apply` (reboot to apply).
      appNotificationSounds.ai-agents = {
        name = "AI Agents";
        source = let
          pack = pkgs.fetchurl {
            url = "https://github.com/mauriciabad/cucuto/releases/download/packs-v2/app.mauri.demo.chiptune-critters-1.2.0.soundpack.zip";
            sha256 = "74bb303d6b833311a345cae64ebc01c2e021a8b2a3744dc655d7d53bd8e8b6c7";
          };
        in
          pkgs.runCommand "ai-agents-chiptune-zip.flac" {
            nativeBuildInputs = [pkgs.unzip pkgs.ffmpeg-headless];
          } ''
            unzip -p ${pack} characters/bee/clips/zip.ogg > clip.ogg
            ffmpeg -nostdin -loglevel error -i clip.ogg \
              -map_metadata -1 -metadata title="AI Agents" \
              -c:a flac -ar 48000 -f flac "$out"
          '';
        packages = [
          "com.anthropic.claude"
          "com.anthropic.aibo"
          "com.openai.chatgpt"
          "ai.x.grok"
          "ai.x.grok.bot"
          "com.moonshot.kimichat"
          "ai.perplexity.app.android"
          "me.rerere.rikkahub"
          "fi.zendit.aven"
          "io.github.mangi.eta"
          "io.heckel.ntfy"
        ];
      };
    };

    keyboard = {
      enable = true;
      driver = ./keyboard;
      layout = flake.inputs.TLTR + "/unexpected-keyboard/tltr.xml";
    };

    koreader = {
      enable = true;
      source = ./koreader;
      plugins = ["koassistant" "fastreader"];
      # FastReader rewrites its RSVP preferences at startup.
      extraBackups = ["settings/fastreader.lua"];
    };

    # Rex hosts for RexPocket (`nix run .#m1-rexpocket -- --serial SERIAL apply`).
    # T3's listeners are home/tty/_rex-lan.nix: LAN and tailnet, plaintext, firewalled
    # to M1 when the firewall is on. The SSH entries reach the same Rex user service
    # over SSH for hosts with no listener.
    rexpocket = {
      enable = true;
      hosts = let
        # Rex runs as `div`'s user service (docs/rex.md). Keys/passwords and the
        # host-key fingerprint are entered/confirmed once in the app.
        inherit (flake.inputs.infra-nixCfg-secrets.network) vps;
        ssh = host: port: {
          inherit host port;
          sshUser = "div";
        };
      in {
        # L1's Rex server exposes its own Tailscale node (`l1-rex`) over HTTPS.
        L1 = {
          host = "l1-rex.tail631d03.ts.net";
          port = 443;
          plaintext = false;
          viaTailscale = true;
        };
        # LAN address; away from home it routes through T1's tailnet subnet route.
        T3.host = "192.168.2.8";
        "T3-ssh" = ssh "192.168.2.8" 22 // {label = "T3 (SSH)";};
        T2 = ssh "192.168.2.171" 22;
        VPS0 = ssh vps.VPS0.address vps.VPS0.sshPort;
        VPS1 = ssh vps.VPS1.address vps.VPS1.sshPort;
        VPS2 = ssh vps.VPS2.address vps.VPS2.sshPort;
      };
      settings = {
        design_mode = "Dark";
        background_alerts = true;
        # The phone's Shellscaled daemon already owns tailnet access.
        tailscale_mode = "External";
      };
    };

    # Syncthing-Fork without the onboarding wizard
    # (`nix run .#m1-syncthing -- --serial SERIAL apply --pair-local L1`).
    # Folder IDs must match the peers'. L1's "default" folder is ~/Sync.
    syncthing = {
      enable = true;
      devices.L1.id = "PR66FUD-TEJB5XS-D7VZRPU-U6FVSZP-6NMHTSC-HZGA7E6-DQRD7LY-7SKJPQ4";
      folders.default = {
        label = "Sync";
        path = "/storage/emulated/0/Sync";
        devices = ["L1"];
      };
      settings = {
        always_run_in_background = true; # start on boot, no app launch needed
        broadcast_service_control = true; # lets the reconciler kick the service
        run_on_wifi = true;
        run_on_metered_wifi = true;
        run_on_mobile_data = false;
        respect_battery_saving = true;
      };
    };

    # UniClipboard (`nix run .#m1-uniclipboard -- --serial SERIAL plan|apply`).
    # Joins L1's desk space; the join itself is a one-time pairing (hosts/README.md).
    uniclipboard = {
      enable = true;
      inherit identity;
      settings = {
        device_name = "M1"; # matches L1/T2/L2 in `uniclip member list`
        enabled = true;
        automatic_capture = true; # auto-send copied
        auto_apply_received = true; # auto-copy received from the desk
      };
      telemetry = false;
    };

    # EnforceDoze (`nix run .#m1-enforcedoze -- --serial SERIAL plan|apply`).
    # `allow` is added to Android's Doze allowlist and is not removed if dropped
    # here. Settings stay off the radios: ColorOS already dozes, and killing
    # Wi-Fi or data would drop Tailscale and messengers the allowlist is meant to keep.
    enforcedoze = {
      enable = true;
      allow = [
        "com.akylas.enforcedoze" # the service whitelists itself; declared so plan can see drift
        # "com.tailscale.ipn" # replaced by shellscaled
        "com.termux.launcher.nix"
        "org.telegram.messenger.web"
        "chat.simplex.app"
        "com.github.catfriend1.syncthingfork"
        "io.heckel.ntfy" # instant delivery holds a connection open; Doze would cut it
        "app.uniclipboard.android"
      ];
      settings = {
        executionMode = "root";
        disableWhenCharging = true;
        showPersistentNotif = false;
        showDisabledNotification = false;
        ignoreLockscreenTimeout = true;
        waitForUnlock = false;
        dozeEnterDelay = 0;
        turnOffWiFiInDoze = false;
        turnOffDataInDoze = false;
        turnOnAirplaneInDoze = false;
        turnOffBluetoothInDoze = false;
        turnOffGPSInDoze = false;
        ignoreIfHotspot = true;
        disableMotionSensors = false; # ColorOS uses the sensors for raise-to-wake and rotation
        turnOffAllSensorsInDoze = false;
        turnOffBiometricsInDoze = false;
        turnOnBatterySaverInDoze = false;
        disableStats = true;
        disableLogcat = true;
      };
    };

    # WaEnhancer and InstaEclipse switches (`nix run .#m1-vector`). Only the
    # hiding switches are set. Dropping one here leaves whatever is on the phone.
    # WaEnhancer's live Ghost Mode toggle lives in WhatsApp, not in these prefs.
    vector = {
      enable = true;
      modules =
        {
          waenhancer.settings = {
            hideread = true;
            hideaudioseen = true;
            hideonceseen = true;
            hideread_group = true;
            hidestatusview = true;
            hidereceipt = true;
            ghostmode_t = true;
            ghostmode_r = true;
            viewonce = true;
          };
          instaeclipse.settings = {
            isGhostSeen = true;
            isGhostTyping = true;
            isGhostScreenshot = true;
            isGhostViewOnce = true;
            isGhostStory = true;
            isGhostLive = true;
            allowScreenshots = true;
            keepEphemeralMessages = true;
            permanentViewMode = true;
            keepUnsentMessages = true;
            keepUnsentInChat = true;
            keepEditHistory = true;
            disableStoryFlipping = true;
            disableSearchHistory = true;
            isAdBlockEnabled = true;
            isAnalyticsBlocked = true;
            disableTrackingLinks = true;
          };
          telgami.settings = {
            HideOnlineStatus = true;
            HideTyping = true;
            HideStoryViewStatus = true;
            HideSeenPrivateChat = true;
            HideSeenChannel = true;
            PreventSecretMediaDeletion = true;
            DisableAds = true;
          };
        }
        // import ./vector/settings.nix;
    };

    # Full per-app reconcilers for BlackOut, XGesture, Cucuto, ntfy, and LightningDSP
    # (`m1-blackout`, `m1-xgesture`, `m1-cucuto`, `m1-ntfy`, `m1-lightningdsp`: plan|apply).
    blackout = import ./blackout.nix;
    xgesture = import ./xgesture.nix;
    cucuto = import ./cucuto.nix {inherit pkgs flake;};
    lightningdsp = import ./lightningdsp.nix;
    ntfy = {
      enable = true;
      defaultBaseUrl = "https://ntfy.sh";
      settings = {
        DarkMode = "2";
        DynamicColors = false;
        MinPriority = "1";
        ConnectionProtocol = "ws"; # WebSockets hold lower overhead than jsonhttp for instant delivery
        UnifiedPushEnabled = true;
        BroadcastEnabled = true;
        MessageBarEnabled = true;
        AutoDelete = "2592000"; # 30 days
        AutoDownload = "1048576"; # 1 MiB
        InsistentMaxPriority = false;
        RecordLogs = false;
      };
      # Private topic subscriptions can live in infra-nixCfg-secrets or be passed via --subscriptions-file.
      subscriptions = flake.inputs.infra-nixCfg-secrets.ntfy.subscriptions or [];
    };

    # Android 17 does not read the legacy restrictions file on M1.
    # Use Titanium's external loader for Chrome Web Store extensions instead.
    titanium = {
      extensions = [
        "ddkjiahejlhfcafbddmgiahcphecmpfh" # uBlock Origin Lite
        "mdjildafknihdffpkfmmpnpoiajfjnjd" # Consent-O-Matic
        "mnjggcdmjocbbbhaepdhchncahnbgone" # SponsorBlock
        "ponfpcnoihfmfllpaingbgckeeldkhle" # Enhancer for YouTube
        "gkkkcomfmldkigajkmljnbpiajbpbgdg" # TWP - Translate Web Pages
        "nngceckbapebfimnlniiiahkandclblb" # Bitwarden
        "jinjaccalgkegednnccohejagnlnfdag" # Violentmonkey
        "hlepfoohegkhhmjieoechaddaejaokhf" # Refined GitHub
        "bggfcpfjbdkhfhfmkjpbhnkhnpjjeomc" # Material Icons for GitHub
        "iaiomicjabeggjcfkbimgmglanimpnae" # Tab Session Manager
        "jhnleheckmknfcgijgkadoemagpecfol" # Auto Tab Discard
      ];
    };

    # Termux Launcher UI settings (`nix run .#m1-launcher -- --serial SERIAL plan|apply|dump|dump-pinned`).
    # Kept out of `deployment`: applying restarts the HOME app and closes terminal sessions.
    termux-launcher = {
      enable = true;
      stores = import ./launcher/settings.nix;
      # Only the apps named here are ours. Everything else is arranged on the phone.
      folders = import ./launcher/folders.nix;
      dock = [
        "com.truecaller"
        "io.github.jqssun.helium"
        "com.openai.chatgpt"
        "com.anthropic.claude"
        "launcher:entry/terminal"
      ];
    };

    thunderbird = {
      enable = true;
      accounts = flake.self.homeConfigurations.L1.config.accounts.email.accounts;
      passwordSecret = "${flake.inputs.infra-nixCfg-secrets}/secrets/comms/email/app-passwords.age";
      package = "net.thunderbird.android.beta";
    };

    # Calendars and contacts for Fossify, from the same accounts as Thunderbird
    # (`nix run .#m1-davx5 -- check`, then `--serial SERIAL plan|apply`). Only my own
    # accounts: the family's would mix their events and contacts into mine.
    davx5 = {
      enable = true;
      accounts = let
        me = flake.inputs.infra-nixCfg-secrets.user.userFullName;
      in
        lib.filterAttrs (_: a: a.realName == me) config.extensions.thunderbird.accounts;
      # L1's helper for the app passwords in Bitwarden Secrets Manager. Its keys drop the
      # digit that sorts an account.
      passwordCommand = name: ["mail-pass" (lib.head (builtins.match "[0-9]*(.*)" name))];
    };

    checks.m1-rikkahub = pkgs.runCommand "m1-rikkahub-tests" {nativeBuildInputs = [pkgs.python3];} ''
      export PYTHONPATH=${keyboardShared}:${sharedLib}
      python3 -B -m unittest discover -s ${sharedLib} -p test_rikkahub.py
      touch "$out"
    '';

    # The script itself runs in M1's nix-on-droid (hosts/droid/M1/nfc.nix).
    checks.m1-nfc = assert lib.all (id: builtins.hasAttr id config.extensions.rexpocket.hosts) nfcHosts;
      pkgs.runCommand "m1-nfc-check" {} ''
        ${pkgs.bash}/bin/bash ${./nfc/test.sh} ${./nfc/m1-nfc.sh}
        touch "$out"
      '';

    packages = {
      m1-rikkahub = pkgs.writeShellApplication {
        name = "m1-rikkahub";
        runtimeInputs = [pkgs.android-tools pkgs.python3];
        text = ''
          export PYTHONPATH=${keyboardShared}:${sharedLib}
          exec python3 -B ${sharedLib}/rikkahub.py \
            --base-url http://192.168.2.8:8317/v1 \
            --model gpt-5.4-nano --model claude-sonnet-4-6 \
            ${lib.cli.toGNUCommandLineShell {} {identity = lib.mapAttrsToList (key: value: "${key}=${value}") identity;}} "$@"
        '';
      };
      # `nix run .#m1-accessibility -- --serial SERIAL plan|apply`, see accessibility/services.nix.
      m1-accessibility = pkgs.writeShellApplication {
        name = "m1-accessibility";
        runtimeInputs = [pkgs.android-tools pkgs.python3];
        text = ''
          exec python3 -B ${./accessibility}/manage.py --services ${json "m1-accessibility.json" (import ./accessibility/services.nix)} "$@"
        '';
      };
      m1-multiroute = pkgs.writeShellApplication {
        name = "m1-multiroute";
        runtimeInputs = [pkgs.android-tools pkgs.python3];
        text = ''
          exec python3 -B ${./routing}/manage.py --policy ${json "m1-multiroute.json" (import ./routing/multiroute.nix)} "$@"
        '';
      };
      # `nix run .#m1-exit-provision -- --serial SERIAL --provider warp|proton|mullvad ./wg.conf`
      m1-exit-provision = pkgs.writeShellApplication {
        name = "m1-exit-provision";
        runtimeInputs = [pkgs.android-tools pkgs.python3];
        text = ''
          exec python3 -B ${kernelsu + /exit/provision.py} "$@"
        '';
      };

      m1-aera-plugins = pkgs.linkFarm "m1-aera-plugins" (lib.mapAttrsToList
        (_: plugin: {
          name = builtins.baseNameOf plugin.url;
          path = pkgs.fetchurl {inherit (plugin) url sha256;};
        }) (import ./recovery/plugins.nix));

      m1-aera-theme = pkgs.writeShellApplication {
        name = "m1-aera-theme";
        runtimeInputs = [pkgs.android-tools pkgs.python3];
        text = ''
          exec python3 -B ${./recovery/aera_theme.py} --manifest ${aeraTheme} "$@"
        '';
      };
    };

    checks = {
      m1-accessibility = pkgs.runCommand "m1-accessibility-tests" {nativeBuildInputs = [pkgs.python3];} ''
        python3 -B -m unittest discover -s ${./accessibility} -p test_manage.py
        touch "$out"
      '';

      m1-exit =
        pkgs.runCommand "m1-exit-tests" {
          nativeBuildInputs = [pkgs.python3];
        } ''
          python3 -B -m unittest discover -s ${kernelsu + /exit} -p test_provision.py
          touch "$out"
        '';

      m1-aera-theme =
        pkgs.runCommand "m1-aera-theme-tests" {
          nativeBuildInputs = [pkgs.python3];
        } ''
          python3 -B -m unittest discover -s ${./recovery} -p test_aera_theme.py
          touch "$out"
        '';

      # launcher/folders.nix may only hold apps declared for M1.
      m1-launcher-folders = let
        inherit (config) apps;
        declared =
          lib.attrNames apps.release
          ++ apps.play
          ++ apps.fdroid.packages
          ++ [
            "com.lightning.dsp" # in the ainur_lightningdsp KernelSU module
            "org.frknkrc44.hma_oss" # kernelsu/hma.nix
            "com.umutk.blackout" # blackout.nix
            config.extensions.thunderbird.package
          ];
        foldered = lib.concatMap (folder: folder.apps) (lib.attrValues config.extensions.termux-launcher.folders);
        # Not Android packages: M1's nix-on-droid profile and the launcher itself provide these.
        # Container apps (`distro:`) are installed by hand, so they stay undeclared.
        builtIn = app:
          lib.hasPrefix "launcher:entry/" app
          || (lib.hasPrefix "x11:linux/" app && !lib.hasPrefix "x11:linux/distro:" app);
        undeclared = lib.filter (app: !builtIn app && !lib.elem (lib.head (lib.splitString "/" app)) declared) foldered;
      in
        lib.throwIf (undeclared != [])
        "launcher/folders.nix holds apps M1 doesn't declare: ${toString undeclared}"
        (pkgs.runCommand "m1-launcher-folders" {} ''touch "$out"'');

      m1-termux-source-lock = let
        pin = (import ../release-sources.nix).termux-launcher-nix.src;
        lock = (builtins.fromJSON (builtins.readFile ./apps.lock.json)).packages."com.termux.launcher.nix";
      in
        pkgs.runCommand "m1-termux-source-lock" {nativeBuildInputs = [pkgs.python3];} ''
          python3 - ${lib.escapeShellArgs [pin.url pin.sha256 lock.url lock.sha256]} <<'PY'
          import base64
          import sys

          pin_url, pin_hash, lock_url, lock_hash = sys.argv[1:]
          if pin_url != lock_url or base64.b64decode(pin_hash.removeprefix("sha256-")).hex() != lock_hash:
              sys.exit("Termux Launcher nvfetcher pin and M1 APK lock differ; refresh and review the APK lock.")
          PY
          touch "$out"
        '';

      m1-termux-x11-repair = pkgs.runCommand "m1-termux-x11-repair" {} ''
        bash ${../../../tests/shell/termux-x11-repair.sh} ${../../../common/hosts/droid-launcher/repair-x11.sh}
        touch "$out"
      '';
    };
  };
}
