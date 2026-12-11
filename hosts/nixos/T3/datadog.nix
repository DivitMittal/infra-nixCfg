{
  imports = [../../../modules/hosts/nixos/datadog-agent.nix];
  homelab.datadog = {
    enable = true;
    openMetrics = true;
  };
}
