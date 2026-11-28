# macOS does not listen on port 22 unless Remote Login is on. Nothing in this
# configuration enabled it, so LAN connections to usb-eth (192.168.2.4) were
# reset. nix-darwin's openssh module enables Apple's sshd; it does not call
# `systemsetup -setremotelogin`, which needs Full Disk Access.
#
# The authorized identity is the agenix recipient key. It lives in
# infra-nixCfg-secrets (`user.sshPublicKey`, the same key secrets/secrets.nix
# publishes to), not in this repo. Keys already in ~/.ssh/authorized_keys
# still work. Password login stays off.
{
  config,
  inputs,
  ...
}: let
  user = config.hostSpec.username;
  sshPubKey = inputs.infra-nixCfg-secrets.user.sshPublicKey;
in {
  services.openssh = {
    enable = true;
    extraConfig = ''
      PasswordAuthentication no
      KbdInteractiveAuthentication no
      ChallengeResponseAuthentication no
      PermitRootLogin no
      AuthorizedKeysFile /etc/ssh/authorized_keys.d/%u .ssh/authorized_keys
    '';
  };

  environment.etc."ssh/authorized_keys.d/${user}".text = "${sshPubKey}\n";
}
