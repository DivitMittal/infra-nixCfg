# Credential CLIs. bws is wrapped so BWS_ACCESS_TOKEN (from agenix) is only
# exposed to bws itself, not every shell child process; op uses interactive
# `op signin` so all vaults (including Private/Personal) are accessible;
# `ente-andcli-sync` + declarative `andcli/config.yaml` + wrapped `andcli`
# connect encrypted Ente Auth exports to andcli.
{
  inputs,
  config,
  lib,
  pkgs,
  hostPlatform,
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
  ## `ente auth export` writes an encrypted Ente Auth JSON backup by default
  ## (Argon2id13 sensitive KDF + libsodium secretstream_xchacha20poly1305),
  ## which matches `andcli -t ente` (plaintext vaults are rejected by andcli).
  ## Declarative `andcli/config.yaml` sets the default vault path/type,
  ## platform clipboard command, session timeout, and Stylix theme.
  ## `ente-andcli-sync` refreshes the local encrypted export atomically
  ## (0700 dir / 0600 file; uses ENTE_CLI_PASSWORD if set or prompts).
  ## The `andcli` wrapper ensures XDG_CONFIG_HOME is set on macOS, raises
  ## `--timeout` to 30s (Ente's 4 GiB·ops Argon2id takes ~5s in Go, right at
  ## andcli's 5s CLI-only default), prints a hint before first sync, and runs
  ## ad-hoc flag overrides against a writable ephemeral config copy so
  ## `andcli`'s `cfg.Persist()` never fails on the read-only Nix store symlink.
  ## `andcliPkg` patches out `SanitizeAndValidate`'s default-parameter log spam
  ## (`missing period/algorithm/digits`) while preserving interactive TTY I/O.
  enteVault = "${config.xdg.dataHome}/andcli/ente-auth.json";

  andcliPkg = pkgs.andcli.overrideAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + ''
        substituteInPlace internal/vaults/entry.go \
          --replace-fail 'log.Printf("%q: missing period, using default (30)", e.Issuer)' "" \
          --replace-fail 'log.Printf("%q: missing algorithm: using default (SHA1)", e.Issuer)' "" \
          --replace-fail 'log.Printf("%q: missing digits: using default (6)", e.Issuer)' ""
      '';
  });

  andcliClipboardCmd =
    if hostPlatform.isDarwin
    then "pbcopy"
    else if hostPlatform.isLinux
    then "${pkgs.wl-clipboard}/bin/wl-copy"
    else "";

  andcliConfig = (pkgs.formats.yaml {}).generate "andcli-config.yaml" ({
      file = enteVault;
      type = "ente";
      clipboard_cmd = andcliClipboardCmd;
      session_timeout = 300;
      options = {
        show_usernames = true;
        show_tokens = false;
      };
    }
    // lib.optionalAttrs (config.lib ? stylix) {
      theme = let
        c = config.lib.stylix.colors.withHashtag;
      in {
        base = c.base0D;
        green = c.base0B;
        yellow = c.base0A;
        red = c.base08;
        grey = c.base03;
        black = c.base00;
        white = c.base05;
      };
    });

  enteAndcliSync = pkgs.writeShellScriptBin "ente-andcli-sync" ''
    set -euo pipefail

    vault="''${ANDCLI_ENTE_VAULT:-${enteVault}}"

    for arg in "$@"; do
      case "$arg" in
        -h|--help)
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
          ;;
        --plaintext)
          printf 'ente-andcli-sync: refusing --plaintext (andcli only accepts encrypted Ente exports).\n' >&2
          exit 1
          ;;
      esac
    done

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

    bin=${lib.escapeShellArg (lib.getExe andcliPkg)}
    default_vault=${lib.escapeShellArg enteVault}
    vault="''${ANDCLI_ENTE_VAULT:-$default_vault}"
    export XDG_CONFIG_HOME="''${XDG_CONFIG_HOME:-${config.xdg.configHome}}"
    cfg="$XDG_CONFIG_HOME/andcli/config.yaml"

    info_only=0
    has_timeout=0
    explicit_vault=0
    dirty=0
    expect_val=0
    end_opts=0
    for arg in "$@"; do
      if [ "$expect_val" -eq 1 ]; then
        expect_val=0
        continue
      fi
      if [ "$end_opts" -eq 1 ]; then
        explicit_vault=1
        dirty=1
        break
      fi
      case "$arg" in
        --)
          end_opts=1
          ;;
        -h|--help|-v|--version)
          info_only=1
          break
          ;;
        --timeout)
          has_timeout=1
          expect_val=1
          ;;
        --timeout=*)
          has_timeout=1
          ;;
        -f|--file|-t|--type|-c|--clipboard-cmd|--session-timeout)
          dirty=1
          expect_val=1
          case "$arg" in
            -f|--file) explicit_vault=1 ;;
          esac
          ;;
        -f=*|--file=*|-t=*|--type=*|-c=*|--clipboard-cmd=*|--session-timeout=*)
          dirty=1
          case "$arg" in
            -f=*|--file=*) explicit_vault=1 ;;
          esac
          ;;
        -q|--query)
          expect_val=1
          ;;
        -*)
          ;;
        *)
          explicit_vault=1
          dirty=1
          break
          ;;
      esac
    done

    if [ "$info_only" -eq 1 ]; then
      exec "$bin" "$@"
    fi

    extra_args=()
    if [ "$has_timeout" -eq 0 ]; then
      extra_args+=(--timeout 30)
    fi

    vault_override=0
    if [ "$explicit_vault" -eq 0 ] && [ "$vault" != "$default_vault" ]; then
      vault_override=1
      dirty=1
    fi

    if [ "$explicit_vault" -eq 0 ] && [ ! -r "$vault" ]; then
      printf "andcli: no Ente vault at %s — run 'ente-andcli-sync' first (or pass an explicit vault file).\n" "$vault" >&2
      exit 1
    fi

    if [ "$vault_override" -eq 1 ]; then
      extra_args+=(-t ente)
    fi

    # `andcli` persists CLI overrides back into `config.yaml` on TUI exit.
    # When declarative `config.yaml` is a read-only Nix store symlink and
    # dirty flags were passed, stage a writable ephemeral copy so TUI exit
    # succeeds without failing on EACCES/EROFS.
    if [ "$dirty" -eq 1 ] && [ -r "$cfg" ] && [ ! -w "$cfg" ]; then
      umask 077
      tmpdir="$(mktemp -d)"
      trap 'rm -rf "$tmpdir"' EXIT
      mkdir -p "$tmpdir/andcli"
      cp -L "$cfg" "$tmpdir/andcli/config.yaml"
      chmod 600 "$tmpdir/andcli/config.yaml"
      export XDG_CONFIG_HOME="$tmpdir"
      if [ "$vault_override" -eq 1 ]; then
        "$bin" "''${extra_args[@]}" "$@" "$vault"
      else
        "$bin" "''${extra_args[@]}" "$@"
      fi
    elif [ "$vault_override" -eq 1 ]; then
      exec "$bin" "''${extra_args[@]}" "$@" "$vault"
    else
      exec "$bin" "''${extra_args[@]}" "$@"
    fi
  '';
in {
  xdg.configFile."andcli/config.yaml".source = andcliConfig;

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
