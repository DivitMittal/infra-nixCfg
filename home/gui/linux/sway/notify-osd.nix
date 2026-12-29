# Notifications (mako) + on-screen display (swayosd) for volume/brightness
# (hardware keybinds managed by tltr-userspace.nix).
# Colours come from stylix; behaviour only here. mako has no animations.
_: {
  services.mako = {
    enable = true;
    settings = {
      "default-timeout" = 5000;
      layer = "overlay";
      "border-size" = 1;
    };
  };

  services.swayosd.enable = true;
}
