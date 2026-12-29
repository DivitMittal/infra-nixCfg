{inputs, ...}: {
  _module.args = {
    # MACs, SSID etc. from the private secrets.
    inherit (inputs.secrets) homelab;
  };

  imports = [(inputs.import-tree ./modules)];
}
