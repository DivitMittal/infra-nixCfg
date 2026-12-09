# Cloudflare WARP via plain WireGuard (wg-quick + wireguard-go), replacing the
# cloudflare-warp GUI cask. Free account registered with wgcf
# (https://github.com/ViRb3/wgcf), no Zero Trust org, no daemon/menubar app.
#
#   sudo wg-quick up warp     # all traffic via WARP
#   sudo wg-quick down warp   # back to the normal route
#   curl -s https://www.cloudflare.com/cdn-cgi/trace | grep warp   # warp=on
#
# On demand (autostart = false), matching T1-T640's `ifup warp`: no launchd
# daemon, so a reboot always returns to the plain network. The private key is
# decrypted by the standalone home-manager agenix agent (home/gui/vpn.nix)
# into ~/.config/agenix; root's wg-quick reads it from there at `up` time.
#
# Regenerating the account (one-time setup was done 2026-12-09):
#   nix run nixpkgs-2605#wgcf -- register --accept-tos && ... generate
#   then in infra-nixCfg-secrets (PQ recipient, see secrets/pqkey.nix):
#     network/L1-warp.wg-private.age  <- PrivateKey from wgcf-profile.conf
#     network/L1-warp-account.age     <- wgcf-account.toml
#   and update address/publicKey below if they changed.
#
# ASL1 imports this directory too; gated to L1 so the two Macs never share
# one WARP device key.
{
  config,
  lib,
  ...
}: let
  user = config.hostSpec.username;
in
  lib.mkIf (config.hostSpec.hostName == "L1") {
    networking.wg-quick.interfaces.warp = {
      autostart = false;
      address = ["172.16.0.2/32" "2606:4700:110:8974:bda6:efe9:f8ba:27da/128"];
      dns = ["1.1.1.1" "1.0.0.1" "2606:4700:4700::1111" "2606:4700:4700::1001"];
      mtu = 1280;
      privateKeyFile = "${config.users.users.${user}.home}/.config/agenix/warp/L1.wg-private";
      peers = [
        {
          publicKey = "bmXOC+F1FxEMF9dyiK2H5/1SUtzH0JuVo51h2wPfgyo=";
          allowedIPs = ["0.0.0.0/0" "::/0"];
          endpoint = "engage.cloudflareclient.com:2408";
          persistentKeepalive = 25;
        }
      ];
    };
  }
