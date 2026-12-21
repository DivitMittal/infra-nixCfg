# Credential CLIs. bws/op tokens come from agenix for headless use.
{
  inputs,
  config,
  lib,
  pkgs,
  ...
}: let
  deferCli = config.infra.lazyPackages.cli;
  deferredLoginClis = [
    pkgs.bitwarden-cli
    pkgs.proton-pass-cli
  ];
  secretsPath = inputs.infra-nixCfg-secrets + "/secrets";
  bwsToken = config.age.secrets."bitwarden/bws-token".path;
  opToken = config.age.secrets."1password/sa-L1-dev".path;
  ## Bitwarden Secrets Manager account lives on the EU cloud. Exported in the
  ## rc (not sessionVariables) so already-running login sessions pick it up.
  posixExports = ''
    export BWS_SERVER_URL=https://vault.bitwarden.eu
    [ -r ${bwsToken} ] && export BWS_ACCESS_TOKEN="$(cat ${bwsToken})"
    [ -r ${opToken} ] && export OP_SERVICE_ACCOUNT_TOKEN="$(cat ${opToken})"
  '';
in {
  home.packages =
    [
      pkgs.custom.bws-bin
      pkgs.keepassxc
      pkgs._1password-cli
      pkgs.custom.ente-cli-bin
      pkgs.andcli
      pkgs.cotp
    ]
    ++ lib.optionals (!deferCli) deferredLoginClis;

  programs.deferredApps.cliPackages = lib.optionals deferCli deferredLoginClis;

  age.secrets = {
    "bitwarden/bws-token".file = secretsPath + "/cloud/bitwarden/bws-token.age";
    "1password/sa-L1-dev".file = secretsPath + "/cloud/1password/sa-L1-dev.age";
  };

  programs.zsh.initContent = posixExports;
  programs.bash.initExtra = posixExports;
  programs.fish.interactiveShellInit = ''
    set -gx BWS_SERVER_URL https://vault.bitwarden.eu
    test -r ${bwsToken}; and set -gx BWS_ACCESS_TOKEN (cat ${bwsToken})
    test -r ${opToken}; and set -gx OP_SERVICE_ACCOUNT_TOKEN (cat ${opToken})
  '';
}
