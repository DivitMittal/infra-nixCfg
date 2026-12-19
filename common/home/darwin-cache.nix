{
  config,
  inputs,
  lib,
  pkgs,
  hostPlatform,
  ...
}: let
  endpoint = "http://192.168.2.8:8080/darwin";
  publicKey = "darwin:M23zZ3tCyh8PKSIwtRe5mrTYja5qChQAWJL6IquQTEk=";
  credentialPath = config.age.secrets.attic-darwin-pull.path;
in {
  config = lib.mkIf hostPlatform.isDarwin {
    age.secrets.attic-darwin-pull = {
      file = inputs.infra-nixCfg-secrets + "/secrets/homelab/attic-darwin-pull.age";
      path = "${config.xdg.configHome}/nix/darwin-cache.netrc";
    };

    nix.settings = {
      extra-substituters = [endpoint];
      extra-trusted-public-keys = [publicKey];
      netrc-file = credentialPath;
    };

    # T3 is only reachable at home or over the tailnet. When it isn't, drop
    # this cache for the directory so `use flake` doesn't sit through Nix's
    # retries (about 30s) before falling back. Any HTTP reply, 401 included,
    # counts as reachable.
    programs.direnv.stdlib = ''
      if ! ${lib.getExe pkgs.curl} --silent --output /dev/null --connect-timeout 1 --max-time 2 ${endpoint}/nix-cache-info \
        && subs=$(nix config show substituters 2>/dev/null | tr ' ' '\n' | grep -vxF ${endpoint} | xargs) \
        && [ -n "$subs" ]; then
        export NIX_CONFIG="''${NIX_CONFIG:+$NIX_CONFIG$'\n'}substituters = $subs"
      fi
    '';

    # The encrypted shared nix.conf optionally includes this file so cache
    # access also survives secret refreshes before the new profile is activated.
    xdg.configFile."nix/darwin-cache.conf".text = ''
      extra-substituters = ${endpoint}
      extra-trusted-public-keys = ${publicKey}
      netrc-file = ${credentialPath}
    '';
  };
}
