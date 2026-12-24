# Exceptions to the phone-wide tunnel. Each list holds user-0 package names, and
# a package may appear in one list only.
#   direct                 never enters a tunnel and is not blocked when one stops
#   warp, proton, mullvad  always leaves through that provider, whatever `egress` says
# A provider pin applies once its profile is provisioned (`nix run .#m1-exit-provision`).
{
  # MultiRoute puts these on a second Wi-Fi network (routing/multiroute.nix).
  direct = ["tv.danmaku.bili" "com.sina.weibo" "com.tencent.mm"];
  warp = ["io.github.jqssun.helium"];
  proton = [];
  mullvad = [];
}
