# Apps zygisk-detach hides from the Play Store, so it never offers updates that
# would replace the Morphe-patched builds mounted by the j-hc KernelSU modules.
# `m1-ksu apply` writes this exact list; an empty list clears it.
[
  "com.google.android.apps.photos"
  "com.google.android.youtube"
  "com.reddit.frontpage"
]
