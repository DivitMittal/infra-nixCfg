_: {
  uci = {
    packageManager = "apk";

    # Deployer key.
    sshKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJpWflssiRPxxQSj4vpS4vIYR5qpZ1biVTscWTkDtstB"
    ];

    settings = {
      system.system = [
        {
          _type = "system";
          hostname = "R1";
        }
      ];

      dropbear.main = {
        _type = "dropbear";
        enable = "1";
        PasswordAuth = "on";
        RootPasswordAuth = "on";
        Port = "22";
      };
    };
  };
}
