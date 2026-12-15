# Apps zygisk-detach hides from the Play Store, so it never offers updates that
# would replace the Morphe-patched builds mounted by the j-hc KernelSU modules,
# or move the Vector-hooked apps past the versions their modules support
# (WaEnhancer for WhatsApp, InstaEclipse for Instagram; see vector/scopes.nix).
# `m1-ksu apply` writes this exact list; an empty list clears it. The same list is
# written to Aurora Store's update blacklist so neither store replaces them.
[
  "com.google.android.apps.photos"
  "com.google.android.youtube"
  "com.instagram.android"
  "com.reddit.frontpage"
  "com.whatsapp"
  # Morphe-patched builds mounted by m1-morphe (../morphe.nix).
  "ai.perplexity.app.android"
  "com.alibaba.aliexpresshd"
  "com.bereal.ft"
  "com.duolingo"
  "com.microsoft.office.outlook"
  "com.tradingview.tradingviewapp"
  # GitHub-release builds (../device.nix); keep the Play Store from replacing them.
  "org.joinmastodon.android"
  "xyz.blueskyweb.app"
]
