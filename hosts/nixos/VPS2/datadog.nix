# The Agent's network check reports the `mullvad` interface. A no-data monitor
# on that device waits until the first three monitors have been applied.
{
  imports = [../../../modules/hosts/nixos/datadog-agent.nix];
  homelab.datadog.enable = true;
}
