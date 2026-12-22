# Declarative Home Assistant control plane (areas, labels, entity metadata,
# and opt-in integrations) managed via OpenTofu with enforced encrypted state.
_: {
  imports = [
    ./areas.nix
    ./labels.nix
    ./scaffolding.nix
  ];

  terraform = {
    required_version = ">= 1.10.0";
    required_providers.homeassistant = {
      source = "toelke/homeassistant";
      version = "= 1.2.0";
    };
    # State and saved plans may hold integration credentials or entity tokens.
    # Never allow plaintext state or plans on disk.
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

  provider.homeassistant = {
    url = "\${var.ha_url}";
    token = "\${var.ha_token}";
  };

  variable = {
    state_passphrase = {
      type = "string";
      sensitive = true;
      description = "State encryption passphrase supplied at runtime; retain it for recovery.";
      validation = {
        condition = "\${length(var.state_passphrase) >= 32}";
        error_message = "Use a persistent state encryption passphrase of at least 32 characters.";
      };
    };
    ha_url = {
      type = "string";
      default = "http://192.168.2.3:8123";
      description = "Base URL of the Home Assistant instance without /api.";
    };
    ha_token = {
      type = "string";
      sensitive = true;
      description = "Long-lived access token of a Home Assistant admin user.";
    };
  };
}
