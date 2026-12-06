# Apps allowed root ("Superuser") in the KernelSU-Next manager.
# `m1-ksu apply` grants these and revokes root from every other installed app.
# com.android.shell (adb) is always left alone so the deploy tooling keeps working.
[
  "com.aurora.store"
  # zygisk-detach companion: writes the module's detach list.
  "com.jhc.detach"
  # DuckUSB (Zygisk) manager: edits /data/adb/modules/duckusb_zygisk/config.json.
  "com.strawing.duckusb.zygisk"
  # Shizuku: starts its server as root on boot, no adb pairing needed.
  "moe.shizuku.privileged.api"
]
