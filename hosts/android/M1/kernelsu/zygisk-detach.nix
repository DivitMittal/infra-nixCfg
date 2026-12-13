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
]
