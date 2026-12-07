# T3 only: an extra plaintext Rex listener on the LAN for RexPocket on M1
# (hosts/android/M1/extensions.nix). Rex cannot identify callers on a TCP port,
# so it needs allowAnonymous. hosts/nixos/T3/rex-lan.nix limits the port to
# M1's fixed DHCP address; nothing else on the LAN can reach it.
_: {
  services.rex = {
    extraListen = ["192.168.2.8:7297"];
    allowAnonymous = true;
  };
}
