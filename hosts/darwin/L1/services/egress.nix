# Tunnels for `egress proton|mullvad|warp|off`. All stay down at boot. Sites and apps
# that should not follow the chosen one are in common/egress/split.nix.
#
# Proton and Mullvad appear once their wg-quick profile is in infra-nixCfg-secrets
# as secrets/network/<HOST>-<provider>-profile.age (PQ recipient). Each device
# needs its own key:
#   nix run .#proton-mint -- --username USER --countries CH,NL --ipv6 \
#     --device-name L1 --output ./proton.conf     # login + TOTP, valid 365 days
#   nix run .#mullvad-wg -- register --account-file FILE --relay HOSTNAME --out ./mullvad.conf
# WARP is declared in ./warp.nix. ASL1 imports this directory too; the host name
# in the file names keeps the two Macs off each other's keys.
{
  config,
  lib,
  inputs,
  ...
}: let
  user = config.hostSpec.username;
  agenixDir = "${config.users.users.${user}.home}/.ssh/agenix";
  profile = name: inputs.infra-nixCfg-secrets + "/secrets/network/${config.hostSpec.hostName}-${name}-profile.age";
  minted = lib.filter (name: builtins.pathExists (profile name)) ["proton" "mullvad"];
in {
  imports = [inputs.ragenix.darwinModules.default];

  # Secrets are PQ (mlkem768x25519) encrypted, which needs age >= 1.3; the
  # module default pkgs.age is 1.3.2 here. Root reads the user's identity
  # (only root and the user can), avoiding a second recipient to rekey.
  age.identityPaths = ["${agenixDir}/id_mlkem" "${agenixDir}/id_ed25519"];
  age.secrets = lib.listToAttrs (map (name:
      lib.nameValuePair "${name}.conf" {
        file = profile name;
        owner = "root";
        group = "wheel";
        mode = "0400";
      })
    minted);

  networking.egress.tunnels = lib.genAttrs minted (name: {profile = config.age.secrets."${name}.conf".path;});
}
