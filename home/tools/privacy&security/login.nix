# Credential stack, split by purpose (terminal only, no GUI apps):
#   - Bitwarden:   everyday passwords             -> bitwarden-cli (`bw`)
#   - Ente Auth:   TOTP/HOTP (replaces bw TOTP + cotp)
#                  -> `ente` CLI (sync, encrypted export, `ente auth code view`)
#                  -> `andcli` TUI over the encrypted ente export
#   - Proton Pass: recovery codes, archival passwords and keys
#                  -> `pass-cli` (proton-pass-cli; GUI not used)
#   - Infra/machine secrets stay in infra-nixCfg-secrets (ragenix).
{
  config,
  lib,
  pkgs,
  ...
}: let
  enteExportDir = "${config.xdg.dataHome}/ente/auth";
  andcliBin = lib.getExe pkgs.andcli;

  # `otp [query]`: TUI over the latest encrypted Ente Auth export, or a
  # direct lookup when a query is given. Refresh the export with `otp-sync`.
  otp = pkgs.writeShellScriptBin "otp" ''
    set -euo pipefail
    latest="$(ls -1t "${enteExportDir}"/ente-auth-*.json 2>/dev/null | head -n1 || true)"
    if [ -z "$latest" ]; then
      echo "otp: no Ente Auth export in ${enteExportDir}; run otp-sync first" >&2
      exit 1
    fi
    if [ "$#" -gt 0 ]; then
      exec ${andcliBin} -t ente -q "$*" "$latest"
    fi
    exec ${andcliBin} -t ente "$latest"
  '';

  # `otp-sync`: pull codes from Ente and write a password-encrypted export.
  # The CLI prompts for the export password; nothing is written in plaintext.
  # ente-cli < 0.3 has no `auth export` and only writes plaintext codes via
  # `ente export`, so refuse instead of silently falling back to that.
  otpSync = pkgs.writeShellScriptBin "otp-sync" ''
    set -euo pipefail
    umask 077
    ente=${lib.getExe' pkgs.ente-cli "ente"}
    if ! "$ente" auth --help 2>/dev/null | grep -qE '^[[:space:]]+export[[:space:]]'; then
      echo "otp-sync: ente-cli ${pkgs.ente-cli.version} lacks 'auth export' (needs >= 0.3.0)" >&2
      exit 1
    fi
    mkdir -p "${enteExportDir}"
    exec "$ente" auth export "${enteExportDir}"
  '';

in {
  home.packages = [
    pkgs.bitwarden-cli
    # Kept until its codes are imported into Ente (migration not done yet).
    pkgs.cotp
    pkgs.ente-cli
    pkgs.andcli
    pkgs.proton-pass-cli
    otp
    otpSync
  ];
}
