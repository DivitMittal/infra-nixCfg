# Credential stack, split by purpose (all raw packages, no wrappers):
#   - Bitwarden (`bw`):           passwords
#   - KeePassXC (`keepassxc`):    passkeys (local .kdbx synced via Syncthing)
#   - Ente Auth (`ente`, `andcli`): TOTP (2FA)
#   - 1Password (`op`):           recovery codes, finance, dev secrets (`Dev` vault)
#   - Bitwarden Secrets (`bws`):  runtime / infra / CI secrets
#
# Headless auth, no GUI apps: agenix decrypts the bws machine-account token and
# the read-only 1Password service-account token; the shell exports them so
# `bws run`/`bws secret get` and `op read`/`op run` work without sign-in.
{
  inputs,
  config,
  pkgs,
  ...
}: let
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
  home.packages = [
    pkgs.bitwarden-cli
    pkgs.custom.bws-bin
    pkgs.keepassxc
    pkgs._1password-cli
    pkgs.proton-pass-cli
    pkgs.custom.ente-cli-bin
    pkgs.andcli
    pkgs.cotp
  ];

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
