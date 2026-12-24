# Mint tools for the profiles that `egress` (L1) and m1_exit (M1) use, and for
# exitVpn on NixOS. They are not part of a host closure. Run them on L1:
#   nix run .#mullvad-wg -- register --account-file ~/.config/agenix/exit/mullvad-account \
#     --relay se-got-wg-001 --out ./mullvad.conf
#   nix run .#proton-mint -- --username USER --countries CH,NL --ipv6 \
#     --device-name L1 --output ./proton.conf
# Proton has no API key. The first run is SRP plus TOTP and caches
# .protonvpn-session.json in the tool's config directory. Certificates last at
# most 365 days; `--renew-serial` extends one without changing its key. Without
# --ipv6 the tunnel has no IPv6 address and IPv6-only sites fail. Age-encrypt each
# profile into the secrets repo as network/<HOST>-<provider>-profile.age.
{lib, ...}: {
  perSystem = {
    pkgs,
    system,
    ...
  }: let
    version = "0.19.1";
    # Hashes are the upstream release checksums.txt entries.
    sources = {
      x86_64-darwin = {
        file = "darwin_amd64";
        hash = "sha256-ng+2fHRuTyfxApPtlkVQDQ2agEfdmtqd2MATebYzXXQ=";
      };
      aarch64-darwin = {
        file = "darwin_arm64";
        hash = "sha256-fjpzID851IkbvUkg76FNS/kYwYH5MXejnkh2EvB2r4c=";
      };
      x86_64-linux = {
        file = "linux_amd64";
        hash = "sha256-hLn7Dkv4BOk1JAz9M75NIFmil0/al6DGNiYQfv6fR5M=";
      };
      aarch64-linux = {
        file = "linux_arm64";
        hash = "sha256-BXlQdbzqRaaL8RyNwhHOS2CVrFK49XzWr/+H/A8M5L0=";
      };
    };
    source = sources.${system} or null;
    protonvpn-wg-confgen = pkgs.stdenvNoCC.mkDerivation {
      pname = "protonvpn-wg-confgen";
      inherit version;
      src = pkgs.fetchurl {
        url = "https://github.com/hatemosphere/protonvpn-wg-confgen/releases/download/v${version}/protonvpn-wg-confgen_${version}_${source.file}.tar.gz";
        inherit (source) hash;
      };
      dontConfigure = true;
      dontBuild = true;
      sourceRoot = ".";
      installPhase = ''
        install -Dm755 protonvpn-wg-confgen $out/bin/protonvpn-wg-confgen
      '';
    };
    mullvad-wg = pkgs.writeShellApplication {
      name = "mullvad-wg";
      runtimeInputs = [pkgs.curl pkgs.jq pkgs.wireguard-tools];
      text = builtins.readFile ../../utils/mullvad-wg.sh;
    };
  in {
    packages = lib.optionalAttrs (source != null) {
      inherit protonvpn-wg-confgen mullvad-wg;
    };
    apps = lib.optionalAttrs (source != null) {
      proton-mint = {
        type = "app";
        program = "${protonvpn-wg-confgen}/bin/protonvpn-wg-confgen";
      };
      mullvad-wg = {
        type = "app";
        program = "${mullvad-wg}/bin/mullvad-wg";
      };
    };
  };
}
