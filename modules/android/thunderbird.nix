# Thunderbird for Android account import, generated from home-manager
# `accounts.email.accounts` (the same ones that drive desktop Thunderbird).
# Produces a K-9/Thunderbird `.k9s` settings file plus a push-and-import tool.
#
# Auth follows desktop: accounts with authMethod 10 (Google OAuth2, Microsoft
# 365) stay XOAUTH2 and need a one-time sign-in in the app. Everything else
# (Gmail/Zoho/iCloud app passwords) uses PLAIN, with passwords injected at run
# time from an age secret with one `accountName=appPassword` line per account.
# The store copy only holds placeholders; the filled file lives on the phone
# just long enough to import, then is deleted.
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.extensions.thunderbird;
  inherit (config.extensions) prefix;

  accounts = lib.filterAttrs (_: a: a.thunderbird.enable or false) cfg.accounts;
  isOAuth = a: ((a.thunderbird.settings "x")."mail.server.server_x.authMethod" or null) == 10;
  passwordAccounts = lib.attrNames (lib.filterAttrs (_: a: !isOAuth a) accounts);
  oauthAccounts = lib.attrNames (lib.filterAttrs (_: isOAuth) accounts);
  placeholder = name: "@@TB_PASSWORD_${name}@@";
  esc = lib.escapeXML;
  # Stable UUID per account so re-importing replaces instead of duplicating.
  uuid = name: let
    h = builtins.hashString "md5" "${cfg.uuidNamespace}/${name}";
    s = i: n: builtins.substring i n h;
  in "${s 0 8}-${s 8 4}-${s 12 4}-${s 16 4}-${s 20 12}";
  security = tls:
    if !tls.enable
    then "NONE"
    else if tls.useStartTls
    then "STARTTLS_REQUIRED"
    else "SSL_TLS_REQUIRED";
  server = tag: type: s: name: a: ''
    <${tag} type="${type}">
      <host>${esc s.host}</host>
      <port>${toString s.port}</port>
      <connection-security>${security s.tls}</connection-security>
      <authentication-type>${
      if isOAuth a
      then "XOAUTH2"
      else "PLAIN"
    }</authentication-type>
      <username>${esc a.userName}</username>${lib.optionalString (!isOAuth a) ''

      <password>${placeholder name}</password>''}
    </${tag}>'';
  account = name: a: ''
    <account uuid="${uuid name}">
      <name>${esc name}</name>
      ${server "incoming-server" "IMAP" a.imap name a}
      ${server "outgoing-server" "SMTP" a.smtp name a}
      <settings>
        <value key="autoDetectNamespace">true</value>
      </settings>
      <identities>
        <identity>
          <name>${esc a.realName}</name>
          <email>${esc a.address}</email>
          <description>${esc name}</description>
        </identity>
      </identities>
    </account>'';
  k9s = pkgs.writeText "${prefix}-thunderbird.k9s" ''
    <?xml version="1.0" encoding="UTF-8"?>
    <k9settings format="1" version="90">
      <accounts>
    ${lib.concatStrings (lib.mapAttrsToList account accounts)}
      </accounts>
    </k9settings>
  '';
in {
  options.extensions.thunderbird = {
    enable = mkEnableOption "Thunderbird for Android account import";
    accounts = mkOption {
      type = types.lazyAttrsOf types.raw;
      default = {};
      description = "home-manager `accounts.email.accounts`; those with thunderbird.enable are exported.";
    };
    passwordSecret = mkOption {
      type = types.str;
      description = "age-encrypted `accountName=appPassword` file for non-OAuth accounts.";
    };
    package = mkOption {
      type = types.str;
      default = "net.thunderbird.android";
      description = "Android package id of the Thunderbird build to launch.";
    };
    uuidNamespace = mkOption {
      type = types.str;
      default = "infra-nixCfg/${config.device.name}/thunderbird";
      description = "Seed for stable per-account UUIDs. Changing it duplicates accounts on re-import.";
    };
  };

  config = mkIf cfg.enable {
    extensions.packages = {
      "${prefix}-thunderbird-settings" = k9s;
      "${prefix}-thunderbird" = pkgs.writeShellApplication {
        name = "${prefix}-thunderbird";
        runtimeInputs = [pkgs.android-tools pkgs.libxml2 pkgs.age pkgs.coreutils];
        text = ''
          serial="''${1:?usage: ${prefix}-thunderbird SERIAL}"
          agenix_dir="''${AGENIX_DIR:-$HOME/.ssh/agenix}"
          secret="''${TB_PASSWORDS_FILE:-${cfg.passwordSecret}}"
          [[ -r $secret ]] || { echo "missing $secret (add comms/email/app-passwords.age to infra-nixCfg-secrets)" >&2; exit 1; }

          ids=()
          for k in "$agenix_dir/id_mlkem" "$agenix_dir/id_ed25519"; do
            [[ -r $k ]] && ids+=(-i "$k")
          done
          declare -A pw=()
          while IFS= read -r line || [[ -n $line ]]; do
            [[ -z $line || $line == \#* ]] && continue
            pw["''${line%%=*}"]="''${line#*=}"
          done < <(age -d "''${ids[@]}" "$secret")

          xml="$(cat ${k9s})"
          missing=()
          for name in ${lib.escapeShellArgs passwordAccounts}; do
            v="''${pw[$name]:-}"
            [[ -z $v ]] && missing+=("$name")
            v="''${v//&/"&amp;"}"; v="''${v//</"&lt;"}"; v="''${v//>/"&gt;"}"
            xml="''${xml//"@@TB_PASSWORD_''${name}@@"/"$v"}"
          done
          ((''${#missing[@]})) && echo "warning: no app password for: ''${missing[*]} (app will prompt)" >&2

          tmp="$(mktemp)"; trap 'rm -f "$tmp"' EXIT
          chmod 600 "$tmp"
          printf '%s\n' "$xml" > "$tmp"
          xmllint --noout "$tmp"

          dest=/sdcard/Download/infra-nixcfg-thunderbird.k9s
          adb -s "$serial" push "$tmp" "$dest" >/dev/null
          adb -s "$serial" shell monkey -p ${cfg.package} -c android.intent.category.LAUNCHER 1 >/dev/null
          echo "pushed ${toString (builtins.length (builtins.attrNames accounts))} accounts to $dest"
          echo "In Thunderbird: Settings > Import settings > pick that file."
          echo "Then sign in (OAuth) to: ${lib.concatStringsSep " " oauthAccounts}"
          read -rp "Press Enter once imported to delete the file from the phone... " _
          adb -s "$serial" shell rm -f "$dest"
          echo "deleted $dest"
        '';
      };
    };

    extensions.checks."${prefix}-thunderbird" =
      pkgs.runCommand "${prefix}-thunderbird-settings-check" {
        nativeBuildInputs = [pkgs.libxml2];
      } ''
        xmllint --noout ${k9s}
        touch "$out"
      '';
  };
}
