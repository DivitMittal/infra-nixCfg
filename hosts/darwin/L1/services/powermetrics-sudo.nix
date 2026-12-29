# Allow Hammerspoon's thermals.lua menubar readout to sample live Intel CPU
# frequency and package power without prompting for a password.
# Pinned to exact arguments on Apple's read-only /usr/bin/powermetrics binary.
# Gated to L1 because ASL1 imports hosts/darwin/L1/services too.
{
  config,
  lib,
  ...
}: {
  config = lib.mkIf (config.hostSpec.hostName == "L1") {
    environment.etc."sudoers.d/powermetrics".text = ''
      %admin ALL=(root) NOPASSWD: /usr/bin/powermetrics --samplers cpu_power -n 1 -i 200
    '';
  };
}
