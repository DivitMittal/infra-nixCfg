# Thunderbird for Android account import, generated from the same
# `accounts.email.accounts` that drive Thunderbird on macOS (L1, private
# `tbAccounts` module). Produces a K-9/Thunderbird `.k9s` settings file.
# No secrets are embedded: every account uses OAuth (XOAUTH2), so the app asks
# you to sign in per account after importing. `m1-thunderbird` pushes the file
# to Download/ and opens the app's import screen.
{self, ...}: {
  perSystem = {
    pkgs,
    lib,
    ...
  }: let
    accounts = lib.filterAttrs (_: a: a.thunderbird.enable or false) self.homeConfigurations.L1.config.accounts.email.accounts;
    esc = lib.escapeXML;
    # Stable UUID per account so re-importing replaces instead of duplicating.
    uuid = name: let
      h = builtins.hashString "md5" "infra-nixCfg/M1/thunderbird/${name}";
      s = i: n: builtins.substring i n h;
    in "${s 0 8}-${s 8 4}-${s 12 4}-${s 16 4}-${s 20 12}";
    security = tls:
      if !tls.enable
      then "NONE"
      else if tls.useStartTls
      then "STARTTLS_REQUIRED"
      else "SSL_TLS_REQUIRED";
    server = tag: type: s: a: ''
      <${tag} type="${type}">
        <host>${esc s.host}</host>
        <port>${toString s.port}</port>
        <connection-security>${security s.tls}</connection-security>
        <authentication-type>XOAUTH2</authentication-type>
        <username>${esc a.userName}</username>
      </${tag}>'';
    account = name: a: ''
      <account uuid="${uuid name}">
        <name>${esc name}</name>
        ${server "incoming-server" "IMAP" a.imap a}
        ${server "outgoing-server" "SMTP" a.smtp a}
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
    k9s = pkgs.writeText "m1-thunderbird.k9s" ''
      <?xml version="1.0" encoding="UTF-8"?>
      <k9settings format="1" version="90">
        <accounts>
      ${lib.concatStrings (lib.mapAttrsToList account accounts)}
        </accounts>
      </k9settings>
    '';
  in {
    packages.m1-thunderbird-settings = k9s;
    packages.m1-thunderbird = pkgs.writeShellApplication {
      name = "m1-thunderbird";
      runtimeInputs = [pkgs.android-tools pkgs.libxml2];
      text = ''
        serial="''${1:?usage: m1-thunderbird SERIAL}"
        xmllint --noout ${k9s}
        dest=/sdcard/Download/infra-nixcfg-thunderbird.k9s
        adb -s "$serial" push ${k9s} "$dest"
        echo "pushed ${toString (builtins.length (builtins.attrNames accounts))} accounts to $dest"
        echo "In Thunderbird: Settings > Import settings > pick that file, then sign in to each account."
        adb -s "$serial" shell monkey -p net.thunderbird.android.beta -c android.intent.category.LAUNCHER 1 >/dev/null
      '';
    };
  };
}
