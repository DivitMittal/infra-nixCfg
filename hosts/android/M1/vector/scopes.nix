# Vector (LSPosed) modules and their app scopes, enforced by `m1-ksu apply` through
# Vector's own CLI (/data/adb/lspd/cli). Each listed module is enabled with exactly this
# scope; an empty list disables it. Installed modules not listed here are disabled.
# Only application scopes from the Nord export; the one system-framework hook ("android")
# is EdgeGesture's, which needs it to draw its overlay and inject taps.
# Switches inside WaEnhancer, InstaEclipse and Telgami are extensions.vector,
# applied by `m1-vector`. The other modules' own settings are not managed.
{
  "com.wmods.wppenhacer" = ["com.whatsapp"];
  "ps.reso.instaeclipse" = ["com.instagram.android"];
  # The Nord used Cherrygram. M1 uses Telegram's official direct-download APK.
  "com.aoya.telegami" = ["org.telegram.messenger.web"];
  # One-handed edge gestures and joystick cursor (Fieldtrans/EdgeGesture). Its own
  # META-INF/xposed/scope.list asks for the system framework only.
  "com.example.edgegesture" = ["android"];
  # Revenge: Discord client mod (plugins/themes) loaded through Xposed.
  "io.github.revenge.xposed" = ["com.discord"];
  # Core Patch N: weakens Android's package-install protections system-wide.
  # "org.lsposed.corepatch" = ["android"];
}
