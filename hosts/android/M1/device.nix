# nix-android device module for the M1 phone (same physical device as the
# nix-on-droid host at hosts/droid/M1/M1.nix — this manages Android/adb-level
# state instead of the Termux/proot environment). See docs/OPTIONS.md at
# github:devindudeman/nix-android for the full option surface.
let
  sources = import ../release-sources.nix;
in {
  device.name = "M1";
  # OnePlus 15R (CPH2767, Snapdragon 8 Gen 5), replacing the Nord 2 (DN2103)
  # in 2026-12. Read from the phone (CPH2767IN / OP612DL1, Android 16,
  # CPH2767_16.0.1.302(EX01), kernel 6.12 GKI) on 2026-12-05; updated to Android 17
  # (SDK 37) on ColorOS 17 (CPH2767_17.0.1.200(EX01), oplusrom V17.0.0) by 2026-12-06.
  # Settings keys below are ColorOS ones; recheck them after major ROM updates.
  device.abi = "arm64-v8a";

  # Raw `settings put` values. device_name/bluetooth_name: shown in About, to BT peers, on the network.
  android.settings = {
    global = {
      device_name = "M1";
      # ColorOS keeps its own copy of the user-set name (Settings > About > Device name)
      # and restores device_name from it; without this, device_name reverts to "OnePlus 15R".
      revise_device_name = "M1";
      # Private DNS (DNS-over-TLS) via Cloudflare.
      private_dns_mode = "hostname";
      private_dns_specifier = "one.one.one.one";
      # No background Wi-Fi scans for location while Wi-Fi is off.
      wifi_scan_always_enabled = 0;
      ble_scan_always_enabled = 0;
      # Don't keep cellular up while on Wi-Fi.
      mobile_data_always_on = 0;
      # Don't auto-enable Wi-Fi near saved networks.
      wifi_wakeup_enabled = 0;
      # Network-provided time and zone.
      auto_time = 1;
      auto_time_zone = 1;
      # Deploy tooling (nix-android, m1-ksu) needs USB debugging; DuckUSB/HMA hide it from apps.
      development_settings_enabled = 1;
      adb_enabled = 1;
      # Animations at twice the speed (stock is 1). Not 0: apps and Termux Launcher read an
      # animator scale of 0 as "reduce motion" and drop their animations altogether.
      window_animation_scale = "0.5";
      transition_animation_scale = "0.5";
      animator_duration_scale = "0.5";
    };
    secure = {
      bluetooth_name = "M1";
      # ColorOS/OxygenOS: hide the gesture navigation pill (replaces HideNavBar, which can't install on 14+).
      hide_gesture_bar_enable = 1;
      # Dark theme (UiModeManager: 1 = light, 2 = dark).
      ui_night_mode = 2;
      # Gesture navigation (0 = 3-button, 2 = gestures).
      navigation_mode = 2;
      screensaver_enabled = 0;
    };
    system = {
      time_12_24 = "12";
      screen_brightness_mode = 1; # adaptive brightness
      accelerometer_rotation = 0; # rotation locked
      haptic_feedback_enabled = 1;
      sound_effects_enabled = 0; # no touch sounds
      # Cap at 120 Hz (panel max 165): little visible difference, noticeably less drain.
      peak_refresh_rate = "120.0";
    };
  };

  # ColorOS secure keyboard is removed by kernelsu/nuke.nix. Theme Store is disabled, not
  # removed, by kernelsu/disable.nix: like KeKeMarket it is a KeKe priv-app, and whiting
  # those out trips ColorOS 17 boot guards.

  # Default-app roles (`cmd role`). Default keyboard is not a role: `m1-keyboard
  # apply` makes Unexpected Keyboard the system IME.
  # Change a value to switch the default; null leaves that role unmanaged.
  android.defaultApps = {
    # Titanium (open-source Chromium, apps.release below) replaced Quetta (closed source).
    browser = "io.github.jqssun.helium";
    home = "com.termux.launcher.nix";
    # Truecaller handles calls (InCallService), texts and contacts; the stock OnePlus
    # Phone/Contacts, Google Contacts and Google Messages are nuked (kernelsu/nuke.nix).
    dialer = "com.truecaller";
    sms = "com.truecaller";
  };

  apps.fdroid.packages = [
    # F-Droid client: removed (kernelsu/uninstall.nix). Apps here still install from the
    # F-Droid repo by hash; Aurora covers manual installs.
    # "org.fdroid.fdroid"
    # Unexpected Keyboard: system default IME; layout + default set by `m1-keyboard apply`.
    "juloo.keyboard2"
    # RootlessJamesDSP: system-wide audio DSP for non-rooted devices. Kept commented out here
    # so non-rooted hosts can inherit it; M1 uses rootful LightningDSP (ainur_lightningdsp in
    # kernelsu/modules.nix) instead.
    # "me.timschneeberger.rootlessjamesdsp"
    # EnforceDoze: belt-and-braces deep Doze on screen-off. ColorOS already dozes after
    # ~1 min, so this is insurance. Allowlist and switches: extensions.enforcedoze.
    # Root is granted in kernelsu/root.nix (it writes deviceidle state via su).
    "com.akylas.enforcedoze"
    # ntfy: push notifications from `ntfy publish` on the other hosts. The F-Droid
    # build has no Firebase, so it keeps its own connection open (instant delivery);
    # Doze allowlisted in extensions.enforcedoze. Topics and any token are added in the app.
    "io.heckel.ntfy"
    # Video Live Wallpaper: loops the spinning Qezta logo (pkgs.custom.qezta-spin.phone).
    # Pick the file once in the app.
    "io.github.codeg0blin.videowallpaper"
    # ShaderEditor: GLSL live wallpapers. Video Live Wallpaper replaced it.
    # "de.markusfisch.android.shadereditor"
    # DAVx5: CalDAV/CardDAV sync for Fossify Calendar and Contacts. Accounts and
    # permissions: extensions.davx5.
    "at.bitfire.davdroid"
  ];
  # The Nix environment is Termux Launcher's Nix edition
  # (com.termux.launcher.nix, from PickleHik3/termux-launcher's `-nix`
  # releases), configured by hosts/droid/M1 (#70). Stock com.termux is not used.

  # Obtainium: removed (kernelsu/uninstall.nix). nix-android pins every app itself now.
  # apps.release."dev.imranr.obtainium".github = "ImranR98/Obtainium";

  # Android client for the Rex terminal multiplexer (GitHub release APK).
  apps.release."me.leaver.rexpocket".github = "leizhiyuan/rexpocket";

  # RikkaHub: LLM chat client. Talks to T3's CLIProxyAPI (OpenAI-compatible provider,
  # base URL http://192.168.2.8:8317/v1 (LAN, or via T1's tailnet subnet route away from home),
  # API key from hosts/nixos/T3/cliproxyapi.nix). Setup notes in README.md.
  apps.release."me.rerere.rikkahub".github = "rikkahub/rikkahub";

  # NexFusion: Vector module, target scopes in vector/scopes.nix.
  apps.release."io.github.a092devs.nexfusion".github = "a092devs/NexFusion";

  # Shizuku: privileged API for other apps, started with root (granted in kernelsu/root.nix).
  # HMA's shizuku_dhizuku preset hides it from the scoped apps.
  # ShizukuPlus (thejaustin/ShizukuPlus) Drop-In build: keeps the stock package id, so the
  # root grant, HMA preset and client detection carry over. Different signer than RikkaApps,
  # so the switch from stock needed a one-time uninstall. Tag pinned via nvfetcher.toml.
  apps.release."moe.shizuku.privileged.api".url = sources.shizukuplus-dropin.src.url;

  # Migrated from the Nord's Obtainium list (GitHub releases preferred over F-Droid).
  # Network and sync.
  # Disabled: replaced by the shellscaled KernelSU module (extensions.nix).
  # apps.release."com.tailscale.ipn".github = "tailscale/tailscale-android";
  # Disabled: replaced by croc (crocgui, below).
  # Pinned by URL: the GitHub lane ranks the 32-bit asset first, which M1 (arm64-only) rejects.
  # apps.release."org.localsend.localsend_app".url = "https://github.com/localsend/localsend/releases/download/v1.19.0/LocalSend-1.19.0-android-arm64v8.apk";
  apps.release."com.github.catfriend1.syncthingfork".github = "researchxxl/syncthing-android";
  # Keepass2Android (online build): Android Credential Manager / passkey provider
  # backed by /storage/emulated/0/Sync/passkeys.kdbx (synced with L1 via Syncthing-Fork).
  # Pinned by URL because releases publish both online/nonet and multi-ABI APKs.
  apps.release."keepass2android.keepass2android".url = "https://github.com/PhilippC/keepass2android/releases/download/v1.16-r2/keepass2android.keepass2android-Signed-arm64.apk";
  apps.release."com.github.howeyc.crocgui".github = "howeyc/crocgui";
  # Home Assistant companion, for T1's instance (http://192.168.2.3:8123). The full build
  # has Google location and push. Pinned by URL: releases also ship minimal, car and Wear APKs.
  apps.release."io.homeassistant.companion.android".url = "https://github.com/home-assistant/android/releases/download/2026.12.3/app-full-release.apk";
  # Background location feeds the Home Assistant map. The battery exemption keeps updates coming.
  android.permissions."io.homeassistant.companion.android".grant = [
    "android.permission.ACCESS_FINE_LOCATION"
    "android.permission.ACCESS_COARSE_LOCATION"
    "android.permission.ACCESS_BACKGROUND_LOCATION"
    "android.permission.ACCESS_LOCAL_NETWORK"
    "android.permission.POST_NOTIFICATIONS"
  ];
  android.batteryOptimization.exempt = [
    "io.homeassistant.companion.android"
  ];
  # UniClipboard: joins the desk's shared clipboard space (home/tools/hid/uniclipboard.nix).
  # Pinned by URL: the repo's latest release rotates across desktop/ios/cli/android tags,
  # so the GitHub lane can't track it. Bump the android/v* tag on updates.
  apps.release."app.uniclipboard.android".url = "https://github.com/UniClipboard/UniClipboard/releases/download/android/v3.8.0-build.264/unic-android-3.8.0-264-arm64-v8a.apk";
  # Files, media and tools.
  # Pinned by URL: the GitHub lane picked the 32-bit "arm" asset, which M1 (arm64-only) rejects.
  apps.release."org.koreader.launcher".url = "https://github.com/koreader/koreader/releases/download/v2026.07.1/koreader-android-arm64-v2026.07.1.apk";
  apps.release."org.fossify.filemanager".github = "FossifyOrg/File-Manager";
  apps.release."org.fossify.gallery".github = "FossifyOrg/Gallery";
  # Fossify Clock and Gallery replace the OnePlus ones (kernelsu/nuke.nix), Fossify Calculator
  # replaces the OnePlus and Google ones (nuke.nix, kernelsu/uninstall.nix). ColorOS 17 ships
  # no voice recorder. Fossify Calendar only shows what the phone's calendar provider holds:
  # Google Calendar is the app that syncs Google accounts into it, so that one stays installed.
  apps.release."org.fossify.clock".github = "FossifyOrg/Clock";
  apps.release."org.fossify.calendar".github = "FossifyOrg/Calendar";
  apps.release."org.fossify.voicerecorder".github = "FossifyOrg/Voice-Recorder";
  apps.release."org.fossify.math".github = "FossifyOrg/Calculator";
  apps.release."org.fossify.contacts".github = "FossifyOrg/Contacts";
  apps.release."com.dp.logcatapp".github = "darshanparajuli/LogcatReader";
  apps.release."com.yeapguy.volumescroll".github = "YeapGuy/VolumeScroll";
  apps.release."de.moekadu.tuner".github = "thetwom/Tuner";
  # Mainland Bilibili and WeChat: official ARM64 builds from app.bilibili.com and weixin.qq.com.
  apps.release."tv.danmaku.bili".url = "https://dl.hdslb.com/mobile/latest/android64/iBiliPlayer-bili.apk";
  apps.release."com.tencent.mm".url = "https://dldir1v6.qq.com/weixin/android/weixin8081android3240_0x28005130_arm64.apk";
  # Bilibili Innocent Lab: Vector module for tv.danmaku.bili (scoped in vector/scopes.nix).
  apps.release."com.Bilibili_Innocent_Lab.xposedmodule".url = "https://github.com/jichuo1/Bilibili_Innocent_Lab/releases/download/v1.2.6/Bilibili_Innocent_Lab-v1.2.6-5b879af9.apk";

  # Messaging and social. Telegram's direct APK (not the Play build).
  apps.release."org.telegram.messenger.web".url = "https://telegram.org/dl/android/apk";
  apps.release."chat.simplex.app".github = "simplex-chat/simplex-chat";
  apps.release."com.jerboa".github = "LemmyNet/jerboa";
  apps.release."org.joinmastodon.android".github = "mastodon/mastodon-android";
  apps.release."xyz.blueskyweb.app".github = "bluesky-social/social-app";
  # Termux Launcher (Nix edition) plugins, signed to match com.termux.launcher.nix. Pinned by URL
  # because each repo's "latest" release is the plain com.termux flavour; bump the nix-v tags.
  apps.release."com.termux.launcher.nix.api".url = "https://github.com/PickleHik3/termux-api/releases/download/nix-v0.53.2/termux-api-nix-app_nix-v0.53.2+github.release.apk";
  apps.release."com.termux.launcher.nix.styling".url = "https://github.com/PickleHik3/termux-styling/releases/download/nix-v0.32.3/termux-styling-app_nix-v0.32.3+github.release_com.termux.launcher.nix.apk";
  apps.release."com.termux.launcher.nix.boot".url = "https://github.com/PickleHik3/termux-boot/releases/download/nix-v0.8.2/termux-boot-nix-app_nix-v0.8.2+github.release.apk";

  # Ente Auth: end-to-end encrypted 2FA codes. Pinned by URL: ente-io/ente is a
  # monorepo whose "latest" release is usually another app; bump the auth-v tag.
  # This is Ente's own GitHub build (io.ente.auth.independent), not the Play or
  # F-Droid one. Its encrypted export is what andcli reads on the computers.
  apps.release."io.ente.auth.independent".url = "https://github.com/ente-io/ente/releases/download/auth-v4.4.27/ente-auth-v4.4.27.apk";

  # Titanium: open-source Chromium build, the default browser (android.defaultApps above).
  apps.release."io.github.jqssun.helium".github = "jqssun/android-titanium-browser";
  apps.release."org.matrix.chromext".url = "https://github.com/Xposed-Modules-Repo/org.matrix.chromext/releases/download/18-3.9.1/ChromeXt-signed.apk";

  # Vector modules are Android APKs, not KernelSU ZIPs.
  apps.release."com.golda.patchertiktok".url = "https://github.com/hik0w/TiktokPatchXposed/releases/download/54-4.5.0/TiktokPatchXposed-4.5.0.apk";
  # MultiRoute: per-app policy routing, dual Wi-Fi and tethering control (LibXposed API 101+).
  # Upstream also requires root. It is deliberately not in kernelsu/root.nix; grant it by hand.
  apps.release."io.github.linoleic.multiroute".url = "https://github.com/Linoleic/MultiRoute/releases/download/10479-1.20.0/MultiRoute-10479-1.20.0.apk";
  # PurpleTV ReVive for official Twitch 31.7.0 or 31.1.2. Avoid the repacked Twitch assets.
  apps.release."io.github.alienware377.purpletvrevive".url = "https://github.com/alienware377/PurpleTV-ReVive/releases/download/v1.9.3-twitch31.7.0/purpletv-revive-1.9.3-module-twitch31.7.0.apk";
  apps.release."com.wmods.wppenhacer".url = "https://github.com/Xposed-Modules-Repo/com.wmods.wppenhacer/releases/download/172-1.7.2_%28A99E1771%29/WaEnhancer-1.7.2.A99E1771.apk";
  # WaEnhancer Business: installed, but off in Vector (vector/scopes.nix).
  apps.release."com.wmods.wppenhacer.w4b".url = "https://github.com/Xposed-Modules-Repo/com.wmods.wppenhacer/releases/download/172-1.7.2_%28A99E1771%29/WaEnhancer-Business-1.7.2.A99E1771.apk";
  # AA Next: Android Auto module.
  apps.release."io.github.rushiranpise.aanext".github = "rushiranpise/aa-next";
  apps.release."ps.reso.instaeclipse".url = "https://github.com/Xposed-Modules-Repo/ps.reso.instaeclipse/releases/download/20-0.8.2-L/InstaEclipse-0.8.2.apk";
  apps.release."com.aoya.telegami".url = "https://github.com/aoya111/Telegami/releases/download/v3.3.4/Telegami-3.3.4-30304.apk";
  apps.release."one.dot.rex".url = "https://github.com/Xposed-Modules-Repo/one.dot.rex/releases/download/2612256-1.9.6.261225/Re.X-1.9.6.apk";
  # InstallerX Revived and its default-installer locker (configure in InxLocker).
  apps.release."com.rosan.installer.x.revived".github = "wxxsfxyzm/InstallerX-Revived";
  apps.release."io.github.chimio.inxlocker".github = "Chimioo/InxLocker";
  # Install only. Leave recording, assistant roles and permissions to the user.
  apps.release."com.kitsumed.shizucallrecorder".github = "kitsumed/ShizuCallRecorder";
  apps.release."io.github.mangi.eta".github = "Mangi-11/Eta";
  # Version-specific Vector modules for M1's ColorOS 17 EX01 build.
  apps.release."eu.hxreborn.cleanshare".url = "https://github.com/hxreborn/cleanshare/releases/download/v3.4.0/app-release.apk";
  apps.release."com.mi.onextbox".url = "https://github.com/MiToverG422/ONextBox/releases/download/V17.0.3.196/onextbox-17.0.3.196-EX01-release.apk";
  # One-handed edge gestures / cursor; Vector module scoped to the system framework.
  # Disabled: superseded by XGestures.
  # apps.release."com.example.edgegesture".github = "Fieldtrans/EdgeGesture";
  # Revenge (Discord mod) Vector module. Pinned by URL: the GitHub lane picked app-debug.apk;
  # bump the numeric tag on updates.
  apps.release."io.github.revenge.xposed".url = "https://github.com/revenge-mod/revenge-xposed/releases/download/1904/app-release.apk";
  # Vector modules captured from the live device (scopes in vector/scopes.nix).
  apps.release."app.mauri.cucuto".url = "https://github.com/mauriciabad/cucuto/releases/download/v1.0.1/cucuto-1.0.1.apk";
  # XGesture (full build, matches the installed APK hash).
  apps.release."com.slideindex.app".url = "https://github.com/qpst4/XGesture/releases/download/v1.99.7/xgesture-1.99.7-full.apk";
  apps.release."ymg.pwcca.facebookgoodies".url = "https://github.com/YMGPwcca/FacebookGoodies/releases/download/v1.5.6/FacebookGoodies-1.5.6.apk";
  apps.release."eu.hxreborn.amznkiller".url = "https://github.com/Xposed-Modules-Repo/eu.hxreborn.amznkiller/releases/download/260402-2.6.1/amznkiller-v2.6.1-release.apk";
  apps.release."io.github.kvmy666.duostatusbar".url = "https://github.com/Xposed-Modules-Repo/io.github.kvmy666.duostatusbar/releases/download/160-2.2.5/DuoStatusBar-2.2.5.apk";
  # LSP Store: Xposed module repository browser.
  apps.release."io.github.tophtab.lspstore".url = "https://github.com/Xposed-Modules-Repo/io.github.tophtab.lspstore/releases/download/11501-1.15.1/LSP-Store-1.15.1.apk";
  # IAmNotADeveloper: hides developer options / USB debugging from the scoped apps.
  # Disabled: superseded by DuckUSB. Left installed, its Vector module is off.
  # apps.release."top.ltfan.notdeveloper".url = "https://github.com/xfqwdsj/IAmNotADeveloper/releases/download/1.7.0/notdeveloper-1.7.0.apk";
  # ONLYOFFICE Documents: no GitHub release APK; vendor's stable direct-download link.
  apps.release."com.onlyoffice.documents".url = "https://download.onlyoffice.com/install/mobile/android/onlyoffice-documents.apk";

  # OSS Document Scanner and CardWallet (monorepo: ossappscollective/OSS-DocumentScanner).
  # Pinned by URL: the repo rotates latest releases across both apps/platforms and ships
  # multi-ABI APKs; bump the android/github tags on updates. Both need HMA overrides in
  # kernelsu/hma.nix so hidden-apps.json doesn't hide com.android.cameraextensions.
  # Different signer than Play Store for documentscanner (one-time uninstall if migrating).
  apps.release."com.akylas.documentscanner".url = "https://github.com/ossappscollective/OSS-DocumentScanner/releases/download/com.akylas.documentscanner/android/github/2.00.4/170/app-arm64-v8a-release.apk";
  apps.release."com.akylas.cardwallet".url = "https://github.com/ossappscollective/OSS-DocumentScanner/releases/download/com.akylas.cardwallet/android/github/2.00.4/93/app-arm64-v8a-release.apk";
  android.permissions."com.akylas.documentscanner".grant = ["android.permission.CAMERA"];
  android.permissions."com.akylas.cardwallet".grant = ["android.permission.CAMERA"];

  # Companion UI for the duckusb_zygisk KernelSU module (granted root in kernelsu/root.nix).
  apps.release."com.strawing.duckusb.zygisk".url = "https://github.com/Bouteillepleine/DuckUSB/releases/download/zygisk-v2.2.5/DuckUSB-zygisk-manager.apk";

  # Open-source root/integrity detectors for checking that hiding works. None get root.
  # Duck Detector only publishes nightlies; bump the tag when re-testing.
  apps.release."com.eltavine.duckdetector".url = "https://github.com/eltavine/Duck-Detector-Refactoring/releases/download/nightly-2026-12-27-d67555f7/Duck.Detector-nightly-2026-12-27-d67555f7.apk";
  apps.release."com.reveny.nativecheck".url = "https://github.com/reveny/Android-Native-Root-Detector/releases/download/v7.7.0/native-root-detector-v7.7.0.apk";
  apps.release."io.github.vvb2060.keyattestation".url = "https://github.com/vvb2060/KeyAttestation/releases/download/v1.8.4/KeyAttestation-v1.8.4.apk";
  # Play Integrity verdicts (github.com/1nikolas/play-integrity-checker-app, MIT). The repo
  # publishes no APKs and a source build would need its own Google Cloud project for the
  # verdict server, so the Play Store build is the only usable one.
  apps.play = [
    # Weibo: c.weibo.cn issues expiring APK links. Play availability varies by region.
    "com.sina.weibo"
    "gr.nikolasspyr.integritycheck"
    # MacroDroid (Premium is a Play purchase): the NFC trigger for host cards, see nfc/.
    "com.arlosoft.macrodroid"
    "com.truecaller" # Truecaller (dialer + sms role holder)
    # Cloudflare 1.1.1.1 + WARP: not used. WARP runs as the m1_exit KernelSU module instead
    # (kernelsu/exit, sing-box TUN with per-app exits).
    # "com.cloudflare.onedotonedotonedotone"
    "com.digilocker.android" # DigiLocker
    "com.wispr.flowapp" # Wispr Flow
    "com.google.android.apps.maps" # Google Maps (system app, Play-updated)
    "com.google.android.apps.adm" # Google Find Hub
    # Aven (aventasks.dev) phone companion: Play is its only official Android source.
    "fi.zendit.aven"
    # Mi Home: Xiaomi cameras and the air purifier. Xiaomi publishes no stable APK URL.
    "com.xiaomi.smarthome"
    # LSPosed Start: tile/shortcut that opens the Vector (LSPosed) manager. Root in kernelsu/root.nix.
    "merbah3266.lsposed.start"
    # AI chat / voice clients (RikkaHub and Eta are declared under apps.release above).
    "ai.x.grok" # Grok
    "ai.x.grok.bot" # Grokbot
    "com.anthropic.claude" # Claude
    "com.anthropic.aibo" # Claude Duet
    "com.openai.chatgpt" # ChatGPT
  ];

  # Termux Launcher, Nix edition: the home for hosts/droid/M1's nix-on-droid.
  # Not `.github`: the repo's "latest" release is the plain-Termux (com.termux)
  # flavour. The release lock additionally records the APK hash and signer.
  apps.release."com.termux.launcher.nix".url = sources.termux-launcher-nix.src.url;
}
