# Shared base for NixOS-WSL distros (WSL, L2W). Imported explicitly by each
# WSL host; the leading underscore keeps import-tree from auto-importing it.
{
  config,
  lib,
  ...
}: {
  # Windows manages networking in WSL2; NetworkManager has no interfaces to
  # bring online and NetworkManager-wait-online fails on switch.
  networking.networkmanager.enable = lib.mkForce false;
  networking.nameservers = [];

  wsl = {
    enable = true;
    defaultUser = lib.mkDefault config.hostSpec.username;
    useWindowsDriver = true;

    interop = {
      includePath = true;
      register = true; # keeps .exe launching working alongside binfmt
    };
    startMenuLaunchers = false;

    wslConf = {
      automount = {
        enabled = true;
        root = "/mnt";
      };
      boot.systemd = true;
      user.default = lib.mkDefault config.wsl.defaultUser;
    };
  };
}
