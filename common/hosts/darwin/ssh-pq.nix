## Post-quantum SSH transport for Apple's sshd (OpenSSH 10.x on macOS 26).
## See common/hosts/nixos/ssh-pq.nix for the rationale.
{
  services.openssh.extraConfig = ''
    KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512,sntrup761x25519-sha512@openssh.com
  '';
}
