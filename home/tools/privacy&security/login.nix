{pkgs, ...}: {
  home.packages = [
    pkgs.bitwarden-cli
    pkgs.cotp
    # 2FA codes in the terminal from an encrypted Ente Auth export
    # (`andcli -t ente <export>`). andcli persists the path and type in its
    # own config, so that stays unmanaged.
    pkgs.andcli
  ];
}
