# Credential CLIs. bws is wrapped so BWS_ACCESS_TOKEN (from agenix) is only
# exposed to bws itself, not every shell child process; op uses interactive
# `op signin` so all vaults (including Private/Personal) are accessible;
# `ente-andcli-sync` + wrapped `andcli` connect Ente Auth exports to andcli.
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
  ## Ente Auth <-> andcli wiring:
  ## `andcli -t ente` reads an encrypted Ente Auth export (plaintext vaults are
  ## rejected by andcli). `ente-andcli-sync` refreshes the local encrypted export
  ## via `ente auth export` (atomic replace, 0700 dir / 0600 file; uses
  ## ENTE_CLI_PASSWORD if set or prompts interactively — no credentials stored).
  ## Running `andcli` without an explicit vault path or `-f`/`-t` opens that
  ## synced Ente vault automatically (override path via ANDCLI_ENTE_VAULT).
  enteVault = "${config.xdg.dataHome}/andcli/ente-auth.json";

  enteAndcliSync = pkgs.writeShellScriptBin "ente-andcli-sync" ''
    set -euo pipefail

    vault="''${ANDCLI_ENTE_VAULT:-${enteVault}}"

    if [ "''${1:-}" = "-h" ] || [ "''${1:-}" = "--help" ]; then
      cat <<'EOF'
    Usage: ente-andcli-sync [ente auth export options...]

    Exports an encrypted Ente Auth backup via `ente auth export` and atomically
    updates the local vault opened by `andcli` ($ANDCLI_ENTE_VAULT, default:
    ${enteVault}).

    Extra arguments (e.g. --offline, --account <name>) are forwarded to
    `ente auth export`. Set ENTE_CLI_PASSWORD for non-interactive export, or
    enter the export password when prompted.
    EOF
      exit 0
    fi

    vault_dir="$(dirname "$vault")"
    umask 077
    mkdir -p "$vault_dir"
    chmod 700 "$vault_dir"

    # `ente auth export --output` expects a non-existent path; write inside a
    # private temp directory in the same parent dir so `mv` is atomic.
    tmpdir="$(mktemp -d "$vault_dir/.ente-export.XXXXXX")"
    trap 'rm -rf "$tmpdir"' EXIT
    tmpfile="$tmpdir/ente-auth.json"

    ${lib.getExe pkgs.custom.ente-cli-bin} auth export --output "$tmpfile" "$@"
    chmod 600 "$tmpfile"
    mv -f "$tmpfile" "$vault"
    printf 'Synced encrypted Ente Auth vault to %s\n' "$vault" >&2
  '';

  andcli = pkgs.writeShellScriptBin "andcli" ''
    set -euo pipefail

    bin=${lib.escapeShellArg (lib.getExe pkgs.andcli)}
    vault="''${ANDCLI_ENTE_VAULT:-${enteVault}}"
    cfg="''${XDG_CONFIG_HOME:-${config.xdg.configHome}}/andcli/config.yaml"

    passthrough=0
    expect_val=0
    end_opts=0
    for arg in "$@"; do
      if [ "$expect_val" -eq 1 ]; then
        expect_val=0
        continue
      fi
      if [ "$end_opts" -eq 1 ]; then
        passthrough=1
        break
      fi
      case "$arg" in
        --)
          end_opts=1
          ;;
        -h|--help|-v|--version|-t|--type|--type=*|-f|--file|--file=*)
          passthrough=1
          break
          ;;
        -c|--clipboard-cmd|-q|--query|--session-timeout|--timeout)
          expect_val=1
          ;;
        -*)
          ;;
        *)
          passthrough=1
          break
          ;;
      esac
    done

    if [ "$passthrough" -eq 1 ]; then
      exec "$bin" "$@"
    elif [ -r "$vault" ]; then
      exec "$bin" -t ente "$@" "$vault"
    elif [ -r "$cfg" ]; then
      exec "$bin" "$@"
    else
      printf "andcli: no Ente vault at %s — run 'ente-andcli-sync' first (or pass an explicit vault file).\n" "$vault" >&2
      exit 1
    fi
  '';
in {
  home.packages =
    [
      bws
      keepassxcCli
      pkgs._1password-cli
      pkgs.custom.ente-cli-bin
      enteAndcliSync
      andcli
    ]
    ++ lib.optionals (!deferCli) deferredLoginClis;

  programs.deferredApps.cliPackages = lib.optionals deferCli deferredLoginClis;

  age.secrets = {
    "bitwarden/bws-token".file = secretsPath + "/cloud/bitwarden/bws-token.age";
    "1password/sa-L1-dev".file = secretsPath + "/cloud/1password/sa-L1-dev.age";
  };
}
