# Shared OpenTofu local-state encryption module (PBKDF2 + AES-GCM, enforced).
# Prevents plaintext state or saved plans from ever touching disk.
_: {
  terraform.encryption = {
    key_provider.pbkdf2.state.passphrase = "\${var.state_passphrase}";
    method.aes_gcm.state.keys = "\${key_provider.pbkdf2.state}";
    state = {
      method = "method.aes_gcm.state";
      enforced = true;
    };
    plan = {
      method = "method.aes_gcm.state";
      enforced = true;
    };
  };

  variable.state_passphrase = {
    type = "string";
    sensitive = true;
    description = "State encryption passphrase supplied at runtime; retain it for recovery.";
    validation = {
      condition = "\${length(var.state_passphrase) >= 32}";
      error_message = "Use a persistent state encryption passphrase of at least 32 characters.";
    };
  };
}
