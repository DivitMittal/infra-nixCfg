# Vector (LSPosed) modules and their app scopes, enforced by `m1-ksu apply` through
# Vector's own CLI (/data/adb/lspd/cli). Each listed module is enabled with exactly this
# scope; an empty list disables it. Installed modules not listed here are disabled.
# Only application scopes from the Nord export; the one system-framework hook ("android")
# is EdgeGesture's, which needs it to draw its overlay and inject taps.
# Module-private settings (inside each module's app) are not covered.
{
  "com.wmods.wppenhacer" = ["com.whatsapp"];
  "ps.reso.instaeclipse" = ["com.instagram.android"];
  # Its Nord target was Cherrygram, which isn't on M1. Add "org.telegram.messenger.web"
  # to hook the official Telegram build instead.
  "com.aoya.telegami" = [];
  # One-handed edge gestures and joystick cursor (Fieldtrans/EdgeGesture). Its own
  # META-INF/xposed/scope.list asks for the system framework only.
  "com.example.edgegesture" = ["android"];
  # Revenge: Discord client mod (plugins/themes) loaded through Xposed.
  "io.github.revenge.xposed" = ["com.discord"];
}
