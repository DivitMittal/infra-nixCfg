## Windows Firewall on L2's Windows boot.
##
## Turning the Private profile off cleared the Windows Security mark by leaving
## that profile unprotected. NetworkingDsc can declare rules, not profile state,
## so the profiles are turned back on here. Desk daemons and Syncthing stay
## reachable from the home LAN and the tailnet, and nowhere else. OpenSSH is
## installed on this boot but not otherwise declared, so its listener is allowed
## by port rather than by a path that moves with the install.
{
  config,
  lib,
  ...
}: let
  # Home LAN (hosts/openwrt/T1-T640) and Tailscale CGNAT. LocalSubnet is not
  # enough: a tailnet peer is not on the interface's subnet.
  trusted = ["192.168.2.0/24" "100.64.0.0/10"];
  user = config.win.user.name;

  allow = name: program: {
    DisplayName = "nix-win: ${name}";
    Group = "nix-win";
    Ensure = "Present";
    Enabled = "True";
    Action = "Allow";
    Direction = "Inbound";
    Profile = ["Any"];
    Program = program;
    RemoteAddress = trusted;
  };

  allowPort = name: port: {
    DisplayName = "nix-win: ${name}";
    Group = "nix-win";
    Ensure = "Present";
    Enabled = "True";
    Action = "Allow";
    Direction = "Inbound";
    Profile = ["Any"];
    Protocol = "TCP";
    LocalPort = [port];
    RemoteAddress = trusted;
  };
in {
  # NetworkingDsc/Firewall has no profile resource.
  win.activationScripts.firewall = {
    deps = ["dsc"];
    text = ''
      Write-Host "nix-win: enabling Windows Firewall on every profile..." -ForegroundColor Cyan
      Set-NetFirewallProfile -Profile Domain,Private,Public -Enabled True
    '';
  };

  # One definition. desk.nix only builds the rule set. Merging a second
  # RemoteAddress into the same DSC resource would be a conflicting definition.
  win.dsc.firewall.rules =
    lib.mapAttrs (_name: rule: rule // {RemoteAddress = trusted;}) config.desk.firewallRules
    // {
      "nix-win Syncthing" = allow "Syncthing" "C:\\Users\\${user}\\scoop\\apps\\syncthing\\current\\syncthing.exe";
      "nix-win OpenSSH" = allowPort "OpenSSH" "22";
    };
}
