# Personal Cachix cache.
#
# This adopts the existing public cache. It never creates a second cache and
# never manages tokens: the provider exposes neither token resources nor cache
# updates. The token remains in infra-nixCfg-secrets.
_: {
  terraform = {
    required_version = ">= 1.10.0";
    required_providers.cachix = {
      source = "registry.terraform.io/takeokunn/cachix";
      version = "= 1.1.0";
    };
    encryption = {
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
  };

  provider.cachix = {};

  variable.state_passphrase = {
    type = "string";
    sensitive = true;
    description = "Persistent passphrase for encrypted state and plans.";
    validation = {
      condition = "\${length(var.state_passphrase) >= 32}";
      error_message = "Retain a state encryption passphrase of at least 32 characters.";
    };
  };

  import = [
    {
      to = "cachix_cache.personal";
      id = "divitmittal";
    }
  ];

  resource.cachix_cache.personal = {
    name = "divitmittal";
    is_public = true;
    lifecycle.prevent_destroy = true;
  };

  output = {
    uri.value = "\${cachix_cache.personal.uri}";
    public_signing_keys.value = "\${cachix_cache.personal.public_signing_keys}";
  };
}
