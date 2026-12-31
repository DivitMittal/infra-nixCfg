# Declarative Home Assistant control plane (areas, labels, entity metadata,
# and opt-in integrations) managed via OpenTofu with enforced encrypted state.
_: {
  imports = [
    ../_common/encryption.nix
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
  };

  provider.homeassistant = {
    url = "\${var.ha_url}";
    token = "\${var.ha_token}";
  };

  variable = {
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
