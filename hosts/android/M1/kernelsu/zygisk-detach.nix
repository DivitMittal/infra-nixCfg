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
  # Morphe-patched Kick (../morphe.nix).
  "com.kick.mobile"
  # Play-installed apps hooked by Vector modules (../vector/scopes.nix). System,
  # ColorOS and Google system packages are left to update normally.
  "com.whatsapp.w4b"
  "tv.twitch.android.app"
  "com.zhiliaoapp.musically"
  "com.ss.android.ugc.trill"
  "com.twitter.android"
  "com.discord"
  "com.facebook.katana"
  "in.amazon.mShop.android.shopping"
  "net.dinglisch.android.taskerm"
  "com.linkedin.android"
  "com.truecaller"
  "in.startv.hotstar"
  "atws.app"
  "com.csam.icici.bank.imobile"
]
