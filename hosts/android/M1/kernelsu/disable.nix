# Apps that neither System App Nuker nor `pm uninstall` can reach, e.g. ColorOS opex apps
# mounted from /mnt/opex (outside the system partitions Nuker whiteouts). `m1-ksu apply`
# runs `pm disable-user --user 0` as root on each one still enabled. Removing an entry does
# not re-enable it: run `adb shell su -c pm enable <package>` by hand.
[
  # Omoji avatar maker (/mnt/opex/com.oplus.Omoji).
  "com.oplus.omoji"
]
