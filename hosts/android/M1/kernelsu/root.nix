# Apps allowed root ("Superuser") in the KernelSU-Next manager.
# `m1-ksu apply` grants these and revokes root from every other installed app.
# com.android.shell (adb) is always left alone so the deploy tooling keeps working.
[
  # Termux (also covers Termux:Boot/API, same shared UID): on-device su and root boot scripts.
  "com.termux.launcher.nix"
  # DuckUSB (Zygisk) manager: edits /data/adb/modules/duckusb_zygisk/config.json.
  "com.strawing.duckusb.zygisk"
  # Blackout (Vector module, vector/scopes.nix).
  "com.umutk.blackout"
  # Shizuku: starts its server as root on boot, no adb pairing needed.
  "moe.shizuku.privileged.api"
  # Fossify File Manager: root browsing of system/data paths.
  "org.fossify.filemanager"
  # LogcatReader: reads all apps' logs via su instead of READ_LOGS grant.
  "com.dp.logcatapp"
  # EnforceDoze: forces deep Doze on screen-off. Needs su to write deviceidle state.
  "com.akylas.enforcedoze"
  # ONextBox: ColorOS customization.
  "com.mi.onextbox"
  # Eta (Mangi-11).
  "io.github.mangi.eta"
  # MultiRoute: per-app policy routing, dual Wi-Fi and tethering control. Needs su for ip rule/route.
  "io.github.linoleic.multiroute"
  # MacroDroid: the NFC host-card trigger sends RUN_COMMAND to com.termux.launcher.nix with
  # `su -c am startservice`, since it can't hold the launcher's RUN_COMMAND permission (nfc/).
  "com.arlosoft.macrodroid"
  # InstallerX Revived: installs as root instead of through Shizuku/session prompts.
  "com.rosan.installer.x.revived"
  # XGesture: root actions (screen off, force-stop, screenshots) from edge gestures.
  "com.slideindex.app"
  # LSPosed Start (Play): quick-settings tile that opens the Vector manager via su.
  "merbah3266.lsposed.start"
  # LightningDSP: rootful AIDL audio DSP manager (talks to ldspctl / ldsp.control).
  "com.lightning.dsp"
  # AA Next (Vector module, vector/scopes.nix): granted root on the phone.
  "io.github.rushiranpise.aanext"
]
