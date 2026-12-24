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
    android = ["tv.danmaku.bili" "com.sina.weibo" "com.tencent.mm"];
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
