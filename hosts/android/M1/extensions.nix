# M1 extensions beyond nix-android's adb-shell surface: shared feature modules
# from modules/hosts/android plus M1-only root tooling (KernelSU, AERA recovery, WARP).
{
  lib,
  pkgs,
  flake,
  ...
}: let
  kernelsu = ./kernelsu;
  json = name: value: pkgs.writeText name (builtins.toJSON value);
  # Every module is fetched into the store by hash; `enable` defaults to true.
  # `absent = true` stages an uninstall instead of fetching an archive.
  ksuManifest = json "m1-ksu-modules.json" (lib.mapAttrs (id: m:
      if m.absent or false
      then {absent = true;}
      else {
        enable = m.enable or true;
        order = m.order or 100;
        archive = pkgs.fetchurl {
          inherit (m) url sha256;
          name = "${id}.zip";
        };
      }) (import (kernelsu + /modules.nix))
    // {
      m1_warp = {
        enable = true;
        archive = import (kernelsu + /warp) {inherit pkgs;};
      };
    });
  ksuArgs = {
    manifest = ksuManifest;
    tailscale = json "m1-tailscale.json" (import (kernelsu + /tailscale.nix));
    root = json "m1-ksu-root.json" (import (kernelsu + /root.nix));
    detach = json "m1-zygisk-detach.json" (import (kernelsu + /zygisk-detach.nix));
    hiding = json "m1-ksu-hiding.json" (import (kernelsu + /hiding.nix));
    duck = json "m1-duckusb.json" (import (kernelsu + /duckusb.nix));
    hma = json "m1-hma-oss.json" (import (kernelsu + /hma.nix));
    nuke = json "m1-app-nuker.json" (import (kernelsu + /nuke.nix));
    vector = json "m1-vector-scopes.json" (import ./vector/scopes.nix);
    uninstall = json "m1-uninstall.json" (import (kernelsu + /uninstall.nix));
  };
  aeraTheme = json "m1-aera-theme.json" (import ./recovery/theme.nix);
  keyboardShared = ../../../modules/hosts/android/keyboard;
  identity = {
    "ro.product.model" = "CPH2767";
    "ro.product.device" = "OP612DL1";
  };
in {
  extensions = {
    keyboard = {
      enable = true;
      driver = ./keyboard;
    };

    koreader = {
      enable = true;
      source = ./koreader;
      plugins = ["koassistant" "fastreader"];
    };

    # Rex hosts for RexPocket (`nix run .#m1-rexpocket -- --serial SERIAL apply`).
    # T3's LAN listener is home/tty/_rex-lan.nix, firewalled to M1's lease.
    rexpocket = {
      enable = true;
      inherit identity;
      hosts.T3.host = "192.168.2.8";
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
      inherit identity;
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

    # Titanium (Chromium) reads Android managed configuration as enterprise
    # policy (`nix run .#m1-managed-config -- --serial SERIAL apply`, then
    # check chrome://policy). Keys are Chromium policy names.
    managedConfig = {
      inherit identity;
      apps."io.github.jqssun.helium" = {
        MetricsReportingEnabled = false;
        BrowserSignin = 0; # no Google account sign-in
        SyncDisabled = true;
        PasswordManagerEnabled = false;
        AutofillCreditCardEnabled = false;
        SearchSuggestEnabled = false;
        TranslateEnabled = false;
        PrivacySandboxPromptEnabled = false;
        PrivacySandboxAdTopicsEnabled = false;
        PrivacySandboxSiteEnabledAdsEnabled = false;
        PrivacySandboxAdMeasurementEnabled = false;
        BlockThirdPartyCookies = true;
        HttpsOnlyMode = "force_enabled";
        DnsOverHttpsMode = "off"; # Android Private DNS (one.one.one.one) already covers DNS
        DefaultBrowserSettingEnabled = false; # android.defaultApps owns the role
        # Chromium counterparts of active extensions in L1's Firefox profile.
        # IDs checked against the Web Store and its CRX update service.
        # Availability does not guarantee Titanium supports their APIs or policy.
        ExtensionInstallForcelist = [
          "ddkjiahejlhfcafbddmgiahcphecmpfh;https://clients2.google.com/service/update2/crx" # uBlock Origin Lite (uBO counterpart)
          "mdjildafknihdffpkfmmpnpoiajfjnjd;https://clients2.google.com/service/update2/crx" # Consent-O-Matic
          "mnjggcdmjocbbbhaepdhchncahnbgone;https://clients2.google.com/service/update2/crx" # SponsorBlock
          "ponfpcnoihfmfllpaingbgckeeldkhle;https://clients2.google.com/service/update2/crx" # Enhancer for YouTube
          "gkkkcomfmldkigajkmljnbpiajbpbgdg;https://clients2.google.com/service/update2/crx" # TWP - Translate Web Pages
          "nngceckbapebfimnlniiiahkandclblb;https://clients2.google.com/service/update2/crx" # Bitwarden
          "jinjaccalgkegednnccohejagnlnfdag;https://clients2.google.com/service/update2/crx" # Violentmonkey
          "hlepfoohegkhhmjieoechaddaejaokhf;https://clients2.google.com/service/update2/crx" # Refined GitHub
          "bggfcpfjbdkhfhfmkjpbhnkhnpjjeomc;https://clients2.google.com/service/update2/crx" # Material Icons for GitHub
          "kefjpfngnndepjbopdmoebkipbgkggaa;https://clients2.google.com/service/update2/crx" # RSSHub Radar
          "donbcfbmhbcapadipfkeojnmajbakjdc;https://clients2.google.com/service/update2/crx" # Ruffle
          "iaiomicjabeggjcfkbimgmglanimpnae;https://clients2.google.com/service/update2/crx" # Tab Session Manager
          "jhnleheckmknfcgijgkadoemagpecfol;https://clients2.google.com/service/update2/crx" # Auto Tab Discard
        ];
      };
    };

    thunderbird = {
      enable = true;
      accounts = flake.self.homeConfigurations.L1.config.accounts.email.accounts;
      passwordSecret = "${flake.inputs.infra-nixCfg-secrets}/secrets/comms/email/app-passwords.age";
      package = "net.thunderbird.android.beta";
    };

    packages = {
      m1-ksu = pkgs.writeShellApplication {
        name = "m1-ksu";
        runtimeInputs = [pkgs.android-tools pkgs.python3];
        text = ''
          export PYTHONPATH=${keyboardShared}
          exec python3 -B ${kernelsu}/ksu.py ${lib.cli.toGNUCommandLineShell {} ksuArgs} "$@"
        '';
      };

      m1-warp-provision = pkgs.writeShellApplication {
        name = "m1-warp-provision";
        runtimeInputs = [pkgs.android-tools pkgs.python3];
        text = ''
          exec python3 -B ${kernelsu + /warp/provision.py} --port ${toString (import (kernelsu + /warp/pilot.nix)).port} "$@"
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
      m1-ksu =
        pkgs.runCommand "m1-ksu-tests" {
          nativeBuildInputs = [pkgs.python3];
        } ''
          export PYTHONPATH=${keyboardShared}
          python3 -B -m unittest discover -s ${kernelsu} -p test_ksu.py
          python3 -B -m unittest discover -s ${kernelsu + /warp} -p test_provision.py
          touch "$out"
        '';

      m1-aera-theme =
        pkgs.runCommand "m1-aera-theme-tests" {
          nativeBuildInputs = [pkgs.python3];
        } ''
          python3 -B -m unittest discover -s ${./recovery} -p test_aera_theme.py
          touch "$out"
        '';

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
