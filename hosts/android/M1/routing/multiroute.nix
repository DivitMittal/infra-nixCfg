let
  module = "io.github.linoleic.multiroute";
  packages = ["tv.danmaku.bili" "com.sina.weibo" "com.tencent.mm"];
  exits = (import ../kernelsu/warp/pilot.nix).apps;
  redirected = builtins.concatLists (builtins.attrValues exits);
  interface = "wlan1";
in
  assert builtins.elem module (import ../kernelsu/root.nix);
  assert builtins.all (pkg: !(builtins.elem pkg redirected)) packages; {
    inherit module interface;
    scopes = (import ../vector/scopes.nix).${module};
    kernelModules = ["zygisksu" "zygisk_vector" "m1_warp"];
    profile = {
      id = "m1-china-wifi";
      name = "M1 China apps (Wi-Fi)";
      enabled = true;
      priority = 0;
      trigger.kind = "manual";
      overrides = builtins.listToAttrs (map (name: {
          inherit name;
          value = interface;
        })
        packages);
    };
  }
