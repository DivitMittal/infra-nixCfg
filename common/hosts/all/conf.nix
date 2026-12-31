{lib, ...}: let
  inherit (lib) mkDefault;
in {
  nix.optimise.automatic = mkDefault true;

  ## Disable non-flake Nix features
  nix.channel.enable = mkDefault false;
  nixpkgs.flake = {
    setFlakeRegistry = mkDefault false;
    setNixPath = mkDefault false;
  };

  ## Transfer & build tuning (verified against Nix 2.35.6 on L1; eval-cores and
  ## lazy-trees are omitted because upstream Nix 2.35.6 does not define them
  ## and nix.checkConfig is enabled)
  nix.settings = {
    download-buffer-size = mkDefault 67108864; # 64 MiB (upstream default: 1 MiB)
    http3 = mkDefault true; # falls back to HTTP/2 if libcurl lacks QUIC
    keep-going = mkDefault true;
  };
}
