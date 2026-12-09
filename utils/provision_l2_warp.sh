#!/usr/bin/env bash
# One-time: installs L2's Cloudflare WARP profile (a wgcf free account,
# infra-nixCfg-secrets network/L2-warp-profile.age) into WireGuard for
# Windows on L2's Windows boot slot, as the on-demand tunnel `warp`.
# Currently unused: the WireGuard.WireGuard winget package is commented out
# in hosts/win/L2/main.nix. Re-enable it there before running this.
#
# nix-win can't deploy the private key without committing it to the store,
# so this runs out of band from a box holding the agenix ML-KEM identity
# (same pattern as utils/provision_l2_ssh_key.sh):
#
#   utils/provision_l2_warp.sh
#
# Then on L2 (elevated):
#   wireguard /installtunnelservice "%USERPROFILE%\.config\wireguard\warp.conf"
#   sc config WireGuardTunnel$warp start= demand   # on demand, like L1
#   net start WireGuardTunnel$warp / net stop WireGuardTunnel$warp
# A reboot therefore returns to the plain network.
#
# Safe to re-run; it overwrites the remote copy and re-applies the ACL.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

target="vanee@192.168.2.6"
ssh_identity="${L2_SSH_IDENTITY:-$HOME/.ssh/agenix/id_ed25519}"
age_identity="${AGE_IDENTITY:-$HOME/.ssh/agenix/id_mlkem}"
ssh_opts=(-o BatchMode=yes -o StrictHostKeyChecking=accept-new -i "$ssh_identity" -o IdentitiesOnly=yes)

secrets="$(nix eval --raw --impure --expr '(builtins.getFlake (toString ./.)).inputs.infra-nixCfg-secrets.outPath')"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
age -d -i "$age_identity" -o "$tmp/warp.conf" "$secrets/secrets/network/L2-warp-profile.age"
# WireGuard for Windows turns on its kill switch for exactly 0.0.0.0/0 or ::/0,
# which also blocks the LAN (and with it SSH from L1). The same coverage as
# split halves skips the kill switch, like T1-T640's 0.0.0.0/1 + 128.0.0.0/1.
sed -i.bak 's|^AllowedIPs = .*|AllowedIPs = 0.0.0.0/1, 128.0.0.0/1, ::/1, 8000::/1|' "$tmp/warp.conf"

# Remote default shell is cmd.exe.
ssh "${ssh_opts[@]}" "$target" 'if not exist .config\wireguard mkdir .config\wireguard'
scp -q "${ssh_opts[@]}" "$tmp/warp.conf" "$target:.config/wireguard/warp.conf"
ssh "${ssh_opts[@]}" "$target" \
  'icacls "%USERPROFILE%\.config\wireguard\warp.conf" /inheritance:r /grant:r %USERNAME%:F /grant:r SYSTEM:F'

echo "Copied warp.conf to $target:.config/wireguard/. Activate on L2 (elevated):"
echo '  wireguard /installtunnelservice "%USERPROFILE%\.config\wireguard\warp.conf"'
echo '  sc config WireGuardTunnel$warp start= demand'
