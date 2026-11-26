# The S100 reached tty1 with fb0 in FB_BLANK_POWERDOWN even though its lid was
# open, the panel was connected and agetty was healthy. Wake that panel and
# enlarge the font so mon1-status (monitoring.nix) is readable on the lid.
# tty1 is the board; tty2-tty6 stay logins. No desktop browser.
{pkgs, ...}: {
  systemd.services.mon1-console-display = {
    description = "Wake MON1's local panel for the status board";
    wantedBy = ["multi-user.target"];
    before = ["mon1-status.service"];
    after = ["systemd-vconsole-setup.service"];
    unitConfig.ConditionPathExists = "/sys/class/graphics/fb0/blank";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [pkgs.util-linux pkgs.kbd];
    script = ''
      printf '0' > /sys/class/graphics/fb0/blank
      # 12x24 fits a 1024x600 panel (about 25 rows) and is readable across a desk.
      setfont -C /dev/tty1 ${pkgs.terminus_font}/share/consolefonts/ter-u24n.psf.gz || true
      # Some framebuffer drivers do not support the VESA power ioctls.
      setterm --term linux --blank 0 < /dev/tty1 > /dev/tty1
      setterm --term linux --powersave off --powerdown 0 < /dev/tty1 > /dev/tty1 || true
    '';
  };
}
