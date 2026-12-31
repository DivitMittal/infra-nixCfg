# Preinstalled user-removable apps (ColorOS ships them under /my_product/del-app-pre, so they
# install as ordinary user apps that App Nuker can't whiteout). `m1-ksu apply` runs
# `pm uninstall --user 0` on each one still present. Reinstall from Play if needed.
[
  # YouTube Music.
  "com.google.android.apps.youtube.music"
  # HeyTap/OnePlus Documents (ships under /my_stock/del-app).
  "andes.oplus.documentsreader"
  # HeyTap Lock Screen Magazine (rotating lockscreen wallpapers and stories).
  "com.heytap.pictorial"
  # F-Droid client (not preinstalled; dropped from device.nix).
  "org.fdroid.fdroid"
  # Obtainium (dropped from device.nix; nix-android tracks app updates).
  "dev.imranr.obtainium"
  # Play Store Ente Auth. The GitHub build (io.ente.auth.independent) is the one
  # device.nix installs; the two package ids install side by side.
  "io.ente.auth"
  # KeePassDX (replaced by Keepass2Android in device.nix).
  "com.kunzisoft.keepass.libre"
  "com.kunzisoft.keepass.free"
  # RootlessJamesDSP (replaced by rootful LightningDSP via ainur_lightningdsp in kernelsu/modules.nix).
  "me.timschneeberger.rootlessjamesdsp"
  # Google Calculator (replaced by Fossify Calculator in device.nix).
  "com.google.android.calculator"
  # Syncthing-Fork (replaced by headless Syncthing in nix-on-droid, hosts/droid/M1/syncthing.nix).
  "com.github.catfriend1.syncthingfork"
]
