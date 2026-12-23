## Windows Firewall on L2's Windows boot.
##
## Desk daemons (Lan Mouse, UniClipboard) register their own allowPrograms and
## promptBlockPrograms via modules/win/desk.nix. Here we enable the reusable
## firewall module, widen trustedCidrs to the home LAN and tailnet, and add
## Syncthing and OpenSSH (which listens from a Scoop path that moves on
## upgrade, so its rule matches TCP 22 instead of an executable path).
{config, ...}: let
  home = config.win.user.homeDirectory;
in {
  windot.firewall = {
    enable = true;

    # Home LAN (hosts/openwrt/R1) and Tailscale CGNAT. LocalSubnet is not
    # enough: a tailnet peer is not on the interface's subnet.
    trustedCidrs = ["192.168.2.0/24" "100.64.0.0/10"];

    allowPrograms.Syncthing.program = "${home}\\scoop\\apps\\syncthing\\current\\syncthing.exe";

    allowPorts.OpenSSH = {
      ports = [22];
      protocol = "TCP";
    };
  };
}
