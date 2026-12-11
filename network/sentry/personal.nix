# Sentry project for the homelab grant. No DSN is exported: this flake does
# not run check-ins.
_: {
  terraform = {
    required_version = ">= 1.10.0";
    required_providers.sentry = {
      source = "jianyuan/sentry";
      version = "= 0.19.0";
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

  variable = {
    state_passphrase = {
      type = "string";
      sensitive = true;
      description = "Persistent passphrase for encrypted state and plans. Decrypt homelab/sentry-tofu-passphrase.age.";
      validation = {
        condition = "\${length(var.state_passphrase) >= 32}";
        error_message = "Retain a state encryption passphrase of at least 32 characters.";
      };
    };
    sentry_organization = {
      type = "string";
      description = "Sentry organization slug from the grant.";
      validation = {
        condition = "\${length(var.sentry_organization) > 0}";
        error_message = "Set TF_VAR_sentry_organization to the grant's organization slug.";
      };
    };
    sentry_team = {
      type = "string";
      description = "Sentry team slug that owns the homelab project.";
      validation = {
        condition = "\${length(var.sentry_team) > 0}";
        error_message = "Set TF_VAR_sentry_team to the team slug.";
      };
    };
  };

  provider.sentry = {};

  resource.sentry_project.homelab = {
    organization = "\${var.sentry_organization}";
    teams = ["\${var.sentry_team}"];
    name = "Homelab";
    slug = "homelab";
    platform = "other";
    default_rules = true;
    data_scrubber = true;
    data_scrubber_defaults = true;
    scrub_ip_addresses = true;
    sensitive_fields = ["authorization" "cookie" "password" "api_key" "api-key" "secret"];
  };
}
