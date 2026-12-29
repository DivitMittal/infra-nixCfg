# L1's public default route. `warp` keeps hosts/darwin/L1/services/warp.nix
# (autostart off, `sudo wg-quick up warp`). Mullvad or Proton replaces that
# interface with `exit` and uses the key home-manager decrypts to
# ~/.config/agenix/exit/. Mint with `nix run .#mullvad-wg` or
# `nix run .#proton-mint`, then set provider, privateKeyFile, address, and peer.
# Store the private key root-owned in system agenix, as warp.nix does.
{lib, ...}: {
  exitVpn.provider = lib.mkDefault "warp";
}
