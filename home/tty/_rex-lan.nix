# T3: extra plaintext Rex listener for RexPocket on M1 (hosts/android/M1/extensions.nix)
# on the LAN address; away from home M1 reaches it through T1's subnet route. Rex cannot
# identify callers on a TCP port, so it needs allowAnonymous. hosts/nixos/T3/rex-lan.nix
# limits the port to M1 if the firewall is on (it is off by default).
_: {
  services.rex = {
    extraListen = ["192.168.2.8:7297"];
    allowAnonymous = true;
  };
}
