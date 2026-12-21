# Credential CLIs. bws is wrapped so BWS_ACCESS_TOKEN (from agenix) is only
# exposed to bws itself, not every shell child process; op uses interactive
# `op signin` so all vaults (including Private/Personal) are accessible.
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
  ];
  secretsPath = inputs.infra-nixCfg-secrets + "/secrets";
  bwsToken = config.age.secrets."bitwarden/bws-token".path;
  ## Expose only keepassxc-cli (no KeePassXC.app / .desktop entry); GUI passkey
  ## handling lives in KeeForge (Darwin) and PassKeeZ (Linux).
  keepassxcCli =
    pkgs.runCommand "keepassxc-cli" {
      meta.mainProgram = "keepassxc-cli";
    } ''
      mkdir -p "$out/bin"
      ln -s "${pkgs.keepassxc}/bin/keepassxc-cli" "$out/bin/keepassxc-cli"
    '';

  ## Bitwarden Secrets Manager account lives on the EU cloud. Wrap `bws` so
  ## BWS_ACCESS_TOKEN never leaks into the store, shell rc, or unrelated child
  ## processes; explicit BWS_SERVER_URL / BWS_ACCESS_TOKEN env vars still win.
  bws = pkgs.symlinkJoin {
    name = "bws-wrapped";
    paths = [pkgs.custom.bws-bin];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/bws \
        --set-default BWS_SERVER_URL https://vault.bitwarden.eu \
        --run 'if [ -z "''${BWS_ACCESS_TOKEN:-}" ] && [ -r "${bwsToken}" ]; then BWS_ACCESS_TOKEN="$(cat "${bwsToken}")"; export BWS_ACCESS_TOKEN; fi'
    '';
    inherit (pkgs.custom.bws-bin) meta;
  };
in {
  home.packages =
    [
      bws
      keepassxcCli
      pkgs._1password-cli
      pkgs.custom.ente-cli-bin
      pkgs.andcli
    ]
    ++ lib.optionals (!deferCli) deferredLoginClis;

  programs.deferredApps.cliPackages = lib.optionals deferCli deferredLoginClis;

  age.secrets = {
    "bitwarden/bws-token".file = secretsPath + "/cloud/bitwarden/bws-token.age";
    "1password/sa-L1-dev".file = secretsPath + "/cloud/1password/sa-L1-dev.age";
  };
}
