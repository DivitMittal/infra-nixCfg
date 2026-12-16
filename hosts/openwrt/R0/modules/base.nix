_: {
  uci = {
    packageManager = "apk";

    # Same deployer key as R1.
    sshKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJpWflssiRPxxQSj4vpS4vIYR5qpZ1biVTscWTkDtstB"
    ];

    settings = {
      system.system = [
        {
          _type = "system";
          hostname = "R0";
          zonename = "Asia/Kolkata";
          timezone = "IST-5:30";
        }
      ];

      # The kit ships root with an empty password; the deploy app sets one
      # from secrets/network/R0.age right after the first nuci deploy. SSH is
      # key-only (nuci installs sshKeys); the password is for the serial
      # console and LuCI.
      dropbear.main = {
        _type = "dropbear";
        enable = "1";
        PasswordAuth = "off";
        RootPasswordAuth = "off";
        Port = "22";
      };
    };

    files = [
      {
        path = "/etc/nuci/reconcile-services";
        executable = true;
        content = ''
          #!/bin/sh
          set -eu

          for hook in /etc/nuci/reconcile.d/*; do
            [ -x "$hook" ] || continue
            "$hook"
          done
        '';
      }
    ];
  };
}
