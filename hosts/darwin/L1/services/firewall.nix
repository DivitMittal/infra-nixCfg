## L1's macOS Application Firewall. It was switched off by hand during LAN
## service maintenance; this keeps it on declaratively and allows only the
## desk services that must accept LAN connections.
##
## ALF ties each allow rule to the binary's code signature, so the rules are
## re-added on every activation (new Nix store paths, re-signed bundles).
{
  config,
  lib,
  pkgs,
  ...
}: let
  fw = "/usr/libexec/ApplicationFirewall/socketfilterfw";
  home = config.hostSpec.home;
  allowed = [
    # Ad-hoc signed, so allowSignedApp does not cover it (port 4242/udp).
    "${home}/Applications/Lan Mouse Desktop.app"
    # Developer ID signed, but a bare executable, which ALF only trusts when listed.
    "${pkgs.custom.uniclipboard-cli-bin}/bin/unicd"
    # Receives L2's RTP L24 audio stream (UDP 192.168.2.4:40124).
    # List both wrapper and wrapped binary because Nix wraps gst-launch-1.0.
    "${pkgs.gst_all_1.gstreamer.bin}/bin/gst-launch-1.0"
    "${pkgs.gst_all_1.gstreamer.bin}/bin/.gst-launch-1.0-wrapped"
  ];
in {
  networking.applicationFirewall = {
    enable = true;
    # Built-in services (sharingd, rapportd, sshd) and Developer ID apps
    # such as Rex Server keep working without per-app rules.
    allowSigned = true;
    allowSignedApp = true;
    blockAllIncoming = false;
    enableStealthMode = true;
  };

  system.activationScripts.postActivation.text = lib.mkAfter ''
    echo ">> application firewall: allowing LAN desk services..."
    ${lib.concatMapStrings (app: ''
        if [[ -e ${lib.escapeShellArg app} ]]; then
          ${fw} --add ${lib.escapeShellArg app} >/dev/null
          ${fw} --unblockapp ${lib.escapeShellArg app} >/dev/null
        fi
      '')
      allowed}
  '';
}
