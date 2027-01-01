{
  lib,
  hostPlatform,
  ...
}: {
  image.baseName = lib.mkForce "nixos-custom-${hostPlatform.system}";
}
