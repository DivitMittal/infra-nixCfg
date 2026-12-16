# Apps that neither System App Nuker nor `pm uninstall` can reach, e.g. ColorOS opex apps
# mounted from /mnt/opex (outside the system partitions Nuker whiteouts). `m1-ksu apply`
# runs `pm disable-user --user 0` as root on each one still enabled. Removing an entry does
# not re-enable it: run `adb shell su -c pm enable <package>` by hand.
# ColorOS re-enables opex apps every boot, so apply also installs
# /data/adb/service.d/m1-disable.sh, which re-disables this list after each boot.
[
  # Omoji avatar maker (/mnt/opex/com.oplus.Omoji).
  "com.oplus.omoji"
  # HeyTap push (MCS) and mobile services (HTMS, ads/push client). Disabled rather than
  # nuked: HeyTap Cloud and Contacts sync bind its push permission.
  "com.heytap.mcs"
  "com.heytap.htms"
  # HeyTap App Market and Instant Apps (platform + card service). Disabled, not nuked:
  # whiting out KeKeMarket and its overlay trips the boot guards on ColorOS 17.
  "com.heytap.market"
  "com.nearme.instant.platform"
  "com.nearme.instant.card"
  # Theme Store (KeKeThemeSpace). Disabled, not nuked: same KeKe boot-guard risk as the
  # market above. ColorOS refuses `pm disable-user` from the adb shell, root only.
  "com.oplus.themestore"
]
