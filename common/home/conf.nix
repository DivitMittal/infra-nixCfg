{
  lib,
  inputs,
  config,
  hostPlatform,
  ...
}: {
  nix = {
    # Expose only nixpkgs (and home-manager) instead of all ~70 flake inputs
    # (which leaked private git+ssh inputs into registry.json and $NIX_PATH).
    registry =
      {
        nixpkgs.flake =
          if hostPlatform.system == "x86_64-darwin"
          then inputs."nixpkgs-2605"
          else inputs.nixpkgs;
        home-manager.flake = inputs.home-manager;
      }
      // lib.optionalAttrs (hostPlatform.system == "x86_64-darwin") {
        "nixpkgs-2605".flake = inputs."nixpkgs-2605";
      };
    nixPath = lib.attrsets.mapAttrsToList (key: value: "${key}=${value.to.path}") config.nix.registry;

    # Other substituters and trusted-public-keys are centralized and deduplicated
    # in common/all/conf.nix (including cache.numtide.com and pre-commit-hooks).
    # Keep only cache.nixos.org here because HM does not append it automatically
    # (unlike nix-darwin / NixOS). Don't re-declare legacy duplicates (numtide.cachix.org).
    settings = {
      substituters = ["https://cache.nixos.org/"];
      trusted-public-keys = ["cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="];
    };

    gc = {
      automatic = true;
      dates =
        if hostPlatform.isDarwin
        then "weekly"
        else "Sun 22:00";
      options = "--delete-old";
    };

    extraOptions = ''
      !include ${config.age.secrets."nix.conf".path}
    '';
  };
}
