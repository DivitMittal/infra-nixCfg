# Vector (LSPosed) modules and their app scopes, enforced by `m1-ksu apply` through
# Vector's own CLI (/data/adb/lspd/cli). Each listed module is enabled with exactly this
# scope; an empty list disables it. Installed modules not listed here are disabled.
# Vector calls the system framework "android" (libxposed scope.list: "system").
# Switches inside WaEnhancer, InstaEclipse and Telgami are extensions.vector,
# applied by `m1-vector`. The other modules' own settings are not managed.
{
  # The consumer build hooks both clients and shares one prefs file.
  "com.wmods.wppenhacer" = ["com.whatsapp" "com.whatsapp.w4b"];
  # WaEnhancer Business is installed but disabled: both builds would hook WhatsApp Business.
  # To use it, uncomment this and drop com.whatsapp.w4b from the consumer build's scope.
  # "com.wmods.wppenhacer.w4b" = ["android" "com.whatsapp.w4b"];
  # AA Next hooks Android Auto.
  "io.github.rushiranpise.aanext" = ["android" "com.google.android.projection.gearhead"];
  "ps.reso.instaeclipse" = ["com.instagram.android"];
  # The Nord used Cherrygram. M1 uses Telegram's official direct-download APK.
  "com.aoya.telegami" = ["org.telegram.messenger.web"];
  # One-handed edge gestures and joystick cursor (Fieldtrans/EdgeGesture). Its own
  # META-INF/xposed/scope.list asks for the system framework only.
  # Disabled: superseded by XGestures.
  # "com.example.edgegesture" = ["android"];
  "io.github.alienware377.purpletvrevive" = ["tv.twitch.android.app"];
  "org.matrix.chromext" = ["io.github.jqssun.helium"];
  "com.golda.patchertiktok" = ["com.zhiliaoapp.musically" "com.ss.android.ugc.trill"];
  # Bilibili Innocent Lab 1.2.5 supports official Bilibili 8.84.0 to 9.23.0.
  "com.Bilibili_Innocent_Lab.xposedmodule" = ["tv.danmaku.bili"];
  # MultiRoute 1.16.2 META-INF/xposed/scope.list, needs root too (not granted here).
  # Upstream also lists the AOSP com.android.networkstack{,.tethering} names; M1 ships
  # only the Google mainline modules, and m1-ksu does not filter absent packages.
  "io.github.linoleic.multiroute" = [
    "android"
    "com.google.android.networkstack.tethering"
    "com.google.android.networkstack"
  ];
  # InxLocker intercepts installer dispatch. Choose InstallerX Revived in its UI.
  "io.github.chimio.inxlocker" = ["android"];
  "eu.hxreborn.cleanshare" = ["android" "com.android.intentresolver" "com.google.android.as"];
  # ONextBox 17.0.3.196 EX01: META-INF/xposed/scope.list for ColorOS 17.
  "com.mi.onextbox" = [
    "android"
    "com.android.systemui"
    "com.oplus.screenshot"
    "com.oplus.screenrecorder"
    "com.android.settings"
    "com.oplus.securitypermission"
    "com.oplus.safecenter"
    "com.coloros.phonemanager"
    "com.oplus.phonemanager"
    "com.coloros.securepay"
    "com.oplus.securepay"
    "com.oplus.games"
    "com.coloros.oshare"
    "com.oplus.ota"
    "com.oplus.sau"
    "com.coloros.colordirectservice"
    "com.oplus.metis"
    "com.oplus.mediacontroller"
    "com.android.permissioncontroller"
    "com.android.launcher"
    "com.oplus.notificationmanager"
    "com.oplus.aod"
    "com.oplus.athena"
    "com.oplus.euicc"
    "com.oplus.wallpapers"
    "com.heytap.colorfulengine"
    "com.heytap.themestore"
    "com.oplus.themestore"
    "com.coloros.gallery3d"
    "com.oplus.multiapp"
    "com.android.phone"
    "com.google.android.googlequicksearchbox"
    "com.google.android.apps.messaging"
    "com.heytap.market"
    "com.finshell.wallet"
    "com.oplus.battery"
    "com.oplus.trafficmonitor"
    "com.oplus.keyboard"
    "com.heytap.pictorial"
    "com.coloros.filemanager"
    "com.heytap.mcs"
    "com.nearme.instant.platform"
    "com.coloros.assistantscreen"
    "com.heytap.quicksearchbox"
    "com.coloros.translate"
    "com.coloros.smartsidebar"
    "com.oplus.appdetail"
    "com.android.packageinstaller"
    "com.oplus.camera"
    "com.heytap.browser"
    "com.coloros.weather2"
    "net.oneplus.weather"
    "com.android.photopicker"
    "com.oplus.engineermode"
    "com.google.android.euicc"
    "com.oplus.stdsp"
  ];
  # Re:X: hooks inside X plus its System UI half.
  "one.dot.rex" = ["com.android.systemui" "com.twitter.android"];
  # Revenge: Discord client mod (plugins/themes) loaded through Xposed.
  "io.github.revenge.xposed" = ["com.discord"];
  # Below: captured from the live device on 2026-12-15.
  # Vector lists the framework as "system" here, which maps to "android".
  "app.mauri.cucuto" = ["android"];
  "com.slideindex.app" = ["android" "com.android.phone" "com.android.providers.telephony"];
  "ymg.pwcca.facebookgoodies" = ["com.facebook.katana"];
  "eu.hxreborn.amznkiller" = ["in.amazon.mShop.android.shopping"];
  "io.github.kvmy666.duostatusbar" = ["com.android.systemui"];
  "io.github.tophtab.lspstore" = ["io.github.tophtab.lspstore"];
  "io.github.mangi.eta" = ["android" "com.android.systemui" "com.google.android.googlequicksearchbox"];
  # NexFusion: spoofing targets chosen in its UI, plus the apps the morphe-nexfusion
  # bundle patches (../morphe.nix, ../extensions.nix). Only one Proton Pass build is
  # installed; m1-ksu skips scope targets that are not.
  "io.github.a092devs.nexfusion" = [
    "ai.perplexity.app.android"
    "com.alibaba.aliexpresshd"
    "com.bereal.ft"
    "com.duolingo"
    "com.kick.mobile"
    "com.microsoft.office.outlook"
    "com.tradingview.tradingviewapp"
    "proton.android.pass"
    "proton.android.pass.fdroid"
    "com.android.vending"
    "com.arlosoft.macrodroid"
    "com.google.android.apps.maps"
    "com.google.android.googlequicksearchbox"
    "com.linkedin.android"
    "com.truecaller"
    "in.startv.hotstar"
    "io.github.a092devs.nexfusion"
  ];
  # IAmNotADeveloper: disabled, superseded by DuckUSB (kernelsu/duckusb.nix), which covers
  # both apps without Xposed hooks in them. Unlisted modules are disabled by `m1-ksu apply`.
  # "top.ltfan.notdeveloper" = ["atws.app" "com.csam.icici.bank.imobile"];
  # Core Patch N: weakens Android's package-install protections system-wide.
  # "org.lsposed.corepatch" = ["android"];
  # Blackout 0.38 (sideloaded, no public release to pin).
  # Native dark-grey apps get AMOLED grey->black + built-in recolor only (no fd_apps/smart_apps).
  "com.umutk.blackout" = [
    "com.android.vending"
    "com.anthropic.claude"
    "com.moonshot.kimichat"
    "com.openai.chatgpt"
    "com.umutk.blackout"
  ];
}
