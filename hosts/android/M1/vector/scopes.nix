# Vector (LSPosed) modules and their app scopes, enforced by `m1-ksu apply` through
# Vector's own CLI (/data/adb/lspd/cli). Each listed module is enabled with exactly this
# scope; an empty list disables it. Installed modules not listed here are disabled.
# Only application scopes: do not restore the Nord's system-wide hooks on M1.
# Module-private settings (inside each module's app) are not covered.
{
  "com.wmods.wppenhacer" = ["com.whatsapp"];
  "ps.reso.instaeclipse" = ["com.instagram.android"];
  # Its Nord target was Cherrygram, which isn't on M1. Add "org.telegram.messenger.web"
  # to hook the official Telegram build instead.
  "com.aoya.telegami" = [];
}
