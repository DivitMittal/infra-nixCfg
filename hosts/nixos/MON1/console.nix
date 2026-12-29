# The built-in panel shows the status page (fleet-screen in status.nix) on tty1.
# Logins are on tty2 to tty6: Alt+F2, and Alt+F1 to come back.
#
# The S100 reached tty1 with fb0 in FB_BLANK_POWERDOWN even though its lid was
# open and the panel was connected, so wake it at boot and keep it awake. No
# desktop browser.
{pkgs, ...}: {
  # 10x20 makes 102 columns by 30 rows on the 1024x600 panel. The page needs 94
  # columns; tests/mon1-monitoring.nix counts its rows.
  console.font = "${pkgs.terminus_font}/share/consolefonts/ter-u20b.psf.gz";

  # logind starts autovt@ on the console it finds active, so mask both.
  systemd.services."getty@tty1".enable = false;
  systemd.services."autovt@tty1".enable = false;

  # Started by the framebuffer itself: the display driver can load after the rest
  # of the boot, and a unit that only checked for fb0 would then be skipped.
  services.udev.extraRules = ''
    ACTION!="remove", SUBSYSTEM=="graphics", KERNEL=="fb0", TAG+="systemd", ENV{SYSTEMD_WANTS}+="mon1-console-display.service"
  '';
  systemd.services.mon1-console-display = {
    description = "Wake MON1's built-in panel";
    after = ["systemd-vconsole-setup.service"];
    serviceConfig.Type = "oneshot";
    path = [pkgs.util-linux];
    script = ''
      printf '0' > /sys/class/graphics/fb0/blank
      setterm --term linux --blank 0 --powersave off --powerdown 0 < /dev/tty1 > /dev/tty1
    '';
  };
}
