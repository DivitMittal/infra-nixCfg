# Split routing, shared by L1 (`egress`) and M1 (m1_exit). Applies while a tunnel is
# on. Whatever is not listed uses the provider that `egress` picked.
#
#   sites    domains, subdomains included
#   android  package names (user 0)
#   darwin   app bundle names without ".app". Safari and other WebKit apps connect
#            from a shared system process, so list their sites instead.
#
# A site wins over the app that opens it. A provider's entries apply on hosts that
# have its profile; elsewhere they follow `egress`.
{
  # Never leaves through a tunnel. On Android these apps bypass sing-box entirely,
  # which MultiRoute needs (hosts/android/M1/routing/multiroute.nix).
  direct = {
    sites = [];
    android = [
      # On the second Wi-Fi, by MultiRoute.
      "tv.danmaku.bili"
      "com.sina.weibo"
      "com.tencent.mm"
      # Banks: these and the groups below expect the phone's own address.
      "com.abnamro.nl.mobile.payments"
      "com.csam.icici.bank.imobile"
      "com.dcb"
      "com.fedmobile"
      "de.number26.android" # N26
      "finance.global.travel.niyo"
      # Brokers
      "atws.app" # Interactive Brokers
      "com.avuscapital.trading212"
      "com.deltaexchangeindia"
      "com.dhan.live"
      "com.dhanoptions.live"
      "com.kotak.neo"
      "com.zerodha.kite3"
      "in.upstox.app"
      # Payments
      "com.citrus.citruspay" # LazyPay
      "com.google.android.apps.nbu.paisa.user" # Google Pay
      "com.google.android.apps.walletnfcrel" # Google Wallet
      # Government
      "com.digilocker.android"
      "in.gov.uidai.pehchaan" # Aadhaar
      "nic.goi.aarogyasetu"
    ];
    darwin = [];
  };
  # Helium stays on WARP even with `egress off`.
  warp = {
    sites = [];
    android = ["io.github.jqssun.helium"];
    darwin = [];
  };
  proton = {
    sites = [];
    android = [];
    darwin = [];
  };
  mullvad = {
    sites = [];
    android = [];
    darwin = [];
  };
}
