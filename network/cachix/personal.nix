# Personal Cachix cache.
#
# This adopts the existing public cache. It never creates a second cache and
# never manages tokens: the provider exposes neither token resources nor cache
# updates. The token remains in infra-nixCfg-secrets.
_: {
  imports = [../_common/encryption.nix];

  terraform = {
    required_version = ">= 1.10.0";
    required_providers.cachix = {
      source = "registry.terraform.io/takeokunn/cachix";
      version = "= 1.1.0";
    };
  };

  provider.cachix = {};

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
