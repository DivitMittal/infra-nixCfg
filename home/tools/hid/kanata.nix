# The TLTR layout via kanata & kanata-tray, from TLTR's own Home Manager module.
# It also builds kanata-tray from source, which covers x86_64-darwin.
{inputs, ...}: {
  imports = [inputs.TLTR.homeManagerModules.default];

  programs.tltr.enable = true;
}
