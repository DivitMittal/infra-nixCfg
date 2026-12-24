# Declarative Remote Login, mirroring the key-only pattern every other
# home-lab box already uses (hosts/nixos/_homelab/base.nix). nix-darwin's
# openssh module enables Apple's sshd without calling
# `systemsetup -setremotelogin` (which needs Full Disk Access).
#
# The authorized identity is the shared agenix recipient key from
# infra-nixCfg-secrets (`user.sshPublicKey`, the same key secrets/secrets.nix
# publishes to), letting T2/T3/L2 SSH into L1/ASL1 without hardcoding the
# pubkey here. Keys already in ~/.ssh/authorized_keys still work. Password and
# root login stay off.
{
  config,
  inputs,
  ...
}: {
  services.openssh = {
    enable = true;
    extraConfig = ''
      PasswordAuthentication no
      KbdInteractiveAuthentication no
      ChallengeResponseAuthentication no
      PermitRootLogin no
    '';
  };

  # nix-darwin serves these from /etc/ssh/nix_authorized_keys.d via
  # AuthorizedKeysCommand. Writing /etc/ssh/authorized_keys.d directly now
  # aborts activation (nix-darwin's stale-key security check).
  users.users.${config.hostSpec.username}.openssh.authorizedKeys.keys = [
    inputs.infra-nixCfg-secrets.user.sshPublicKey
  ];
}
