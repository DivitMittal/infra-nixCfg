## ntfy (ntfy.sh): publish and subscribe to push notifications over HTTP,
## e.g. `ntfy pub <topic> "build done"` or `ntfy pub --done <topic> make`.
## Topics are never set here: a topic name is effectively a password on
## the public server, so pass it per command or keep it in the secrets repo.
{
  inputs,
  config,
  pkgs,
  lib,
  hostPlatform,
  ...
}: let
  # Optional access token (for reserved topics on ntfy.sh or a self-hosted
  # server with auth). Create it with
  # `agenix -e secrets/comms/ntfy-token.age` in infra-nixCfg-secrets; until
  # then the CLI works anonymously.
  secretFile = inputs.infra-nixCfg-secrets + "/secrets/comms/ntfy-token.age";
  haveSecret = builtins.pathExists secretFile;

  # NTFY_TOKEN is read by both `ntfy publish` and `ntfy subscribe`. The
  # token is read from the decrypted file at run time and never reaches the
  # store or the shell environment; an explicit NTFY_TOKEN still wins.
  ntfy =
    if haveSecret
    then
      pkgs.symlinkJoin {
        name = "ntfy-with-token";
        paths = [pkgs.ntfy-sh];
        nativeBuildInputs = [pkgs.makeWrapper];
        postBuild = ''
          wrapProgram $out/bin/ntfy \
            --run 'if [ -z "''${NTFY_TOKEN-}" ] && [ -r "${config.age.secrets."ntfy/token".path}" ]; then NTFY_TOKEN="$(<"${config.age.secrets."ntfy/token".path}")"; export NTFY_TOKEN; fi'
        '';
      }
    else pkgs.ntfy-sh;

  # ntfy reads os.UserConfigDir()/ntfy/client.yml.
  configDir =
    if hostPlatform.isDarwin
    then "Library/Application Support"
    else lib.removePrefix "${config.home.homeDirectory}/" config.xdg.configHome;

  deferCli = config.infra.lazyPackages.cli;
in {
  age.secrets."ntfy/token" = lib.mkIf haveSecret {file = secretFile;};

  home.packages = lib.optional (!deferCli) ntfy;

  programs.deferredApps.extraApps = lib.optionalAttrs deferCli {
    ntfy = {
      package = ntfy;
      exe = "ntfy";
      cliOnly = true;
    };
  };

  home.file."${configDir}/ntfy/client.yml".source = (pkgs.formats.yaml {}).generate "ntfy-client.yml" {
    # Point this at a self-hosted server to make it the default for short
    # topic names; full URLs work regardless.
    default-host = "https://ntfy.sh";
  };
}
