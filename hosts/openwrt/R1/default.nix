{
  inputs,
  # "dmz" (R0 DMZ-forwards to a static WAN) or "pppoe" (R0 bridged, two
  # PPPoE lines + mwan3). See modules/network.nix.
  wanMode ? "dmz",
  ...
}: {
  _module.args = {
    inherit wanMode;
    # MACs, SSID etc. from the private secrets.
    inherit (inputs.secrets) homelab network;
  };

  imports = [(inputs.import-tree ./modules)];
}
