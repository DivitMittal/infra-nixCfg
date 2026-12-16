{
  self,
  lib,
  ...
}: {
  # Automatically generate ISO packages from the iso-class nixosConfigurations.
  # Selected by name (not by probing config.system.build ? isoImage), so listing
  # packages/apps doesn't fully evaluate every host, which would force the
  # private secrets input and break `nix run github:...` for other users.
  perSystem = {system, ...}: {
    packages = lib.attrsets.optionalAttrs (system == "x86_64-linux") (
      lib.attrsets.mapAttrs' (
        name: config:
          lib.attrsets.nameValuePair name config.config.system.build.isoImage
      ) (
        lib.attrsets.filterAttrs (
          name: _: name == "iso" || lib.strings.hasSuffix "-iso" name
        )
        self.nixosConfigurations
      )
    );
  };
}
