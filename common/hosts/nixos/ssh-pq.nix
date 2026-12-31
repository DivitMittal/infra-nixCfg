## Post-quantum SSH transport. Only hybrid PQ key exchanges are offered, so a
## recorded session can't be decrypted later by a quantum adversary
## ("harvest now, decrypt later"). Every client in this fleet runs
## OpenSSH >= 9.0 (sntrup761) and most >= 9.9 (ML-KEM), so nothing classical
## is needed. Host/user keys stay ed25519: signatures only matter at
## connection time, so they aren't exposed to retroactive attacks.
{lib, ...}: {
  services.openssh.settings.KexAlgorithms = lib.mkDefault [
    "mlkem768x25519-sha256"
    "sntrup761x25519-sha512"
    "sntrup761x25519-sha512@openssh.com"
  ];
}
