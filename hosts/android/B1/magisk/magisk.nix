# B1's Magisk modules (extensions.magisk.modules, from nix-android-extensions),
# applied by `nix run .#b1-magisk -- --serial SERIAL [plan|apply]`.
# Attribute names equal each zip's module.prop `id=`. Reboot to activate.
# Considered and left out on a Wi-Fi-only Android 11 reader with no Play
# Integrity needs: Zygisk stacks (NeoZygisk, Vector, HMA), PlayIntegrityFix,
# SUSFS, and NoMount (KernelSU metamodule, not applicable to Magisk).
{
  media,
  pkgs,
}: let
  sources = import ../../release-sources.nix;
  tracked = name: pkgs.fetchurl {inherit (sources.${name}.src) url sha256;};
in {
  b1-media = {
    archive = "${media}/b1-media.zip";
    enable = true;
  };
  # Systemless hosts ad/tracker blocking, shared pin with M1. Fewer page
  # elements means fewer e-ink refreshes in EinkBro and Feeder's article view.
  Re-Malwack = {
    archive = "${tracked "re-malwack"}";
    enable = true;
  };
}
