## OpenSSH on L2's Windows boot.
##
## Uses modules/win/sshd.nix to lock down sshd_config, keep the Scoop sshd
## service Automatic + Running without restarting an active session, and
## maintain C:\ProgramData\ssh\administrators_authorized_keys with strict ACLs.
_: {
  windot.sshd = {
    enable = true;
    # Same public key as hosts/darwin/L1/services/ssh.nix.
    authorizedKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHiaeSJP9C/rfe4nldhwrXjCJ3qP4qTWreR4lHMr/1BI homelab-agenix"
    ];
  };
}
