# Bluetooth for desktop NixOS hosts, picked through `desktop` in ../enum.nix.
# Server/headless hosts (WSL, colima, VPS1/VPS2) intentionally have no Bluetooth —
# no hardware, no point enabling.
#
# Enables the bluez5 daemon and loads kernel modules; replaces the bare `bluez`
# package that used to live in common/hosts/nixos/misc.nix. Add
# `services.bluetooth.audioSupport = true;` here if you pair BT headsets/speakers
# (pulls in PipeWire/PulseAudio modules).
_: {
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };
}
