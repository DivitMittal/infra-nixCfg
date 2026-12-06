# Root-hiding state that `m1-ksu plan` checks and `m1-ksu apply` enforces.
# Changes take effect after a reboot (SUSFS reads its config during boot).
{
  # `ksud feature set NAME VALUE`, persisted with `ksud feature save`.
  features = {
    # Unmount module overlays/binds for apps without root. Without this every app
    # sees the ReVanced, Re-Malwack and NoMount mounts.
    kernel_umount = 1;
    # Sanitize /sys/fs/selinux results for app UIDs.
    selinux_hide = 1;
    # Rooted adbd is a giveaway; deploy tooling uses `adb shell su` instead.
    adb_root = 0;
  };

  # Keys in /data/adb/susfs4ksu/config.sh (the susfs4ksu module's persistent config).
  susfs = {
    # Register module bind mounts for try_umount at boot.
    auto_try_umount = "1";
    # 1 = set uname at boot-completed with the strings below. The stock kernel reports
    # "...-Wild", which detectors match on.
    spoof_uname = "1";
    # Stock OnePlus GKI 6.12.69 release string and build line, as recorded in
    # Bouteillepleine/OnePlus-BakaSu_NMS configs/a16/OP15-6.12.69.json (same GKI branch).
    kernel_version = "'6.12.69-android16-6-g5fd39602326e-ab16372235-4k'";
    kernel_build = "'#1 SMP PREEMPT Thu Sep 17 08:57:15 UTC 2026'";
    # Hide loop devices used by modules.
    hide_loops = "1";
    # Unmount Vector/LSPosed dex2oat binds for non-root apps.
    force_hide_lsposed = "1";
    # Not enabled: hide_cusrom only matches lineage/crdroid paths (stock OxygenOS here),
    # and spoof_cmdline only rewrites verifiedbootstate=orange, which is already green.
  };

  # Paths that must not exist. /data/adb/modules/disable is deliberately not listed:
  # Re-Malwack's post-fs-data.sh recreates it every boot (it touches
  # /data/adb/modules/$id/disable for an id it reads as empty). It is not a module,
  # and apps cannot read /data/adb, so it is harmless.
  absentPaths = [
    # NoMount's bootloop guard. It trips on any boot that doesn't reach boot-completed
    # (first setup, a forced restart) and then stays off, which silently stops every module
    # mount, App Nuker's whiteouts included. A real bootloop re-trips it on the next boot.
    "/data/adb/nomount/disable"
  ];
}
