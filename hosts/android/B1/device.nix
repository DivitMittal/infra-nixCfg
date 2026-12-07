# B1: owner-confirmed C69_M_STAR firmware; verify the received unit with b1-device.
{lib, ...}: {
  imports = [
    ./debloat/debloat.nix
    ./apps.nix
  ];

  device.name = "B1";
  device.abi = "arm64-v8a";

  apps.cleanup = "none";

  # The shared Syncthing module grants Android 13+ runtime permissions; SDK 30
  # has neither, so `pm grant` fails. Storage/background app-ops still apply.
  android.permissions."com.github.catfriend1.syncthingfork".grant = lib.mkForce [];

  # Replace the frontlight action on this edition, which has no frontlight.
  # b1-device reloads Onyx's mapping after a successful nix-android switch.
  android.settings = {
    global = {
      KEYCODE_BACK = builtins.toJSON {
        keySet = ["KEYCODE_BACK"];
        shortPressAction = "";
        longPressAction = "KEYCODE_APP_SWITCH";
        repeat = false;
      };
      key_custom_side_key_short_press_enable = 0;
      # E-ink: animations only cause ghosting and extra full refreshes.
      window_animation_scale = "0.0";
      transition_animation_scale = "0.0";
      animator_duration_scale = "0.0";
      stay_on_while_plugged_in = 0;
    };
    system = {
      screen_off_timeout = 300000;
      # Onyx power-off after 15 min asleep; no frontlight, so no dimming step.
      auto_poweroff_timeout = 900000;
      dim_screen = 0;
    };
  };

  # B1 is a reader. Disable optional apps and printing, plus diagnostics and
  # NFC that were already disabled on the received unit.
  boox.disabledPackages = [
    "com.android.bips"
    "com.android.egg"
    "com.android.nfc"
    "com.android.printservice.recommendation"
    "com.bia.tt"
    "com.onyx.android.production.test"
    "com.onyx.factorytest"
    "com.onyx.mail"
    # Batch 2 (2026-12-07): Wi-Fi-only reader, so telephony, voice-activation,
    # XR and CTS shims are unused. Mainline cell-broadcast module/service kept.
    "com.android.calllogbackup"
    "com.android.cellbroadcastreceiver"
    "com.android.cts.ctsshim"
    "com.android.cts.priv.ctsshim"
    "com.android.smspush"
    "com.qualcomm.embms"
    "com.qualcomm.qti.dynamicddsservice"
    "com.qualcomm.qti.sva"
    "com.qualcomm.qti.uimGbaApp"
    "com.qualcomm.qti.xrvd.service"
    "vendor.qti.iwlan"
  ];
}
