# System apps removed by the System App Nuker module (whiteouts over the system APK,
# so they survive factory-image updates and can't be re-enabled from Settings).
# `m1-ksu apply` writes /data/adb/system_app_nuker/nuke_list.txt as exactly this list and
# runs the module's nuke.sh; reboot to activate. Removing an entry restores the app.
# Prefer android.packages.disabled in device.nix for anything you might want back quickly.
[
  # OnePlus/HeyTap browser.
  "com.heytap.browser"
  # Chrome. WebView is the separate com.google.android.webview, so web content in apps is unaffected.
  "com.android.chrome"
  # OnePlus calculator, weather app and compass. com.coloros.weather.service stays:
  # the lockscreen weather widgets read from it.
  "com.oneplus.calculator"
  "net.oneplus.weather"
  "com.coloros.compass2"
  # OnePlus/HeyTap video player.
  "com.coloros.video"
  # Google TV (formerly Play Movies & TV).
  "com.google.android.videos"
  # Gmail.
  "com.google.android.gm"
  # O+ Connect (OPSynergy, PC/tablet cross-device link) and its DeviceHub backend.
  "com.oplus.linker"
  "com.oplus.devicehub"
  # Nearby OPPO/OnePlus device beacon cards and the accessory quick-pair framework.
  "com.oplus.beaconlink"
  "com.heytap.accessory"
  # Melody, the OnePlus/OPPO earbuds companion app.
  "com.oplus.melody"
  # Facebook/Meta preloads: silent app installer, out-of-Play updater, telemetry service.
  "com.facebook.system"
  "com.facebook.appmanager"
  "com.facebook.services"
  # ColorOS tracing, log collection and DCS usage statistics.
  "com.oplus.onetrace"
  "com.oplus.logkit"
  "com.oplus.statistics.rom"
  # Kids Space and the built-in user manual.
  "com.coloros.childrenspace"
  "com.coloros.operationManual"
  # More telemetry: Gleaner usage collector, Postman log uploader, OLC log collector.
  "com.oplus.gleanerservice"
  "com.oplus.postmanservice"
  "com.oplus.olc"
  # OPPO Pay and Payment protection. (Omoji lives on /mnt/opex: see disable.nix.)
  "com.oplus.pay"
  "com.oplus.securepay"
  # OnePlus Phone/Contacts and Google Contacts. Truecaller is the dialer and sms app
  # (device.nix defaultApps); com.android.incallui and the contacts provider stay.
  "com.android.contacts"
  "com.google.android.contacts"
  # Google Messages (updated system app: its /data copy is uninstalled first).
  "com.google.android.apps.messaging"
  # ColorOS secure keyboard (/product/app/OplusSecurityKeyboard), pops up on password
  # fields. Unexpected Keyboard is the system IME. Not an IME service itself.
  "com.oplus.securitykeyboard"
  # OnePlus Clock and Photos (the stock gallery). Fossify Clock and Gallery replace them.
  # Private Safe (com.oplus.encryption) is a separate app and opens from the OnePlus file manager.
  "com.oneplus.deskclock"
  "com.oneplus.gallery"
  # HeyTap/ColorOS Shelf (swipe-down card panel, /product/app/AssistantScreen; updated
  # system app, its /data copy is uninstalled first).
  "com.coloros.assistantscreen"
  # Microsoft Link to Windows (/product/priv-app/LinktoWindows; updated system app,
  # its /data copy is uninstalled first) and its Device Integration Service and
  # Cross Device Service Broker backends.
  "com.microsoft.appmanager"
  "com.microsoft.deviceintegrationservice"
  "com.microsoftsdk.crossdeviceservicebroker"
  # ColorOS Global Search (/product/priv-app/GlobalSearch, ad-backed search panel).
  # Only the stock OplusLauncher search bar uses it; home is Termux Launcher.
  "com.oppo.quicksearchbox"
  # ColorOS AI suite: AI assistant (Play-updated), AI Mind Space/memory, AI Writer,
  # AI Call Assistant and the AgentOS backend (Matrix, Play-updated). Claude holds the
  # assistant role. AIUnit, AON and AISeal stay: they were kept for the stock gallery's
  # matting/OCR plugins, and nobody has checked what else uses them.
  "com.oplus.aiassistant"
  "com.oplus.aimemory"
  "com.oplus.aiwriter"
  "com.oplus.aicall"
  "com.oplus.matrix"
  # O Roaming (Redtea soft-SIM travel data store, /product/app/SoftsimRedteaRoaming).
  "com.redteamobile.roaming"
  # OnePlus auto-installer config (installs partner apps after setup). Nuked on the phone.
  "android.autoinstalls.config.oneplus"
]
