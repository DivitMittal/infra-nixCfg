# DuckUSB (Zygisk) config, enforced on /data/adb/modules/duckusb_zygisk/config.json by
# `m1-ksu apply`. Unlisted keys keep their on-device value. Hooks read the file when each
# app process starts, so apply force-stops the targets.
{
  paused = false;
  spoofSettings = true;
  spoofProps = true;
  spoofUsbState = false;
  hideNotif = true;
  coverQueryPath = true;
  verboseLog = false;
  # Framework mode hooks system_server and masks adb/usb props for targets.
  hookSystemServer = true;
  frameworkMode = true;
  frameworkAllApps = false;
  # Apps that must not see USB/wireless debugging or Developer Options.
  targets = [
    # Took over from IAmNotADeveloper (disabled in vector/scopes.nix).
    "atws.app"
    "com.anthropic.aibo"
    "com.anthropic.claude"
    "com.csam.icici.bank.imobile"
    "com.dcb"
    "com.fedmobile"
  ];
}
