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
  # the clock/lockscreen weather widgets read from it.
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
]
