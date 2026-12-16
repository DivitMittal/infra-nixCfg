_: {
  # The T2122A has a single tri-colour LED (red/green/blue on GPIO 2/3/4,
  # active low) and no ledctl in OpenWrt; triggers are UCI system.led
  # sections. Same mapping the port's docs verified: blue follows the
  # 2.4 GHz AP, red is a heartbeat, green:power stays solid via its DTS alias.
  uci.settings.system = {
    led_wifi = {
      _type = "led";
      name = "WiFi";
      sysfs = "blue:wan";
      trigger = "netdev";
      dev = "phy0-ap0";
      mode = "link tx rx";
      default = "0";
    };
    led_status = {
      _type = "led";
      name = "Status";
      sysfs = "red:status";
      trigger = "heartbeat";
      default = "0";
    };
  };

  # The port's docs add these as anonymous `uci add system led` sections;
  # drop those so they don't double up with the named ones above.
  uci.files = [
    {
      path = "/etc/nuci/reconcile.d/20-leds";
      executable = true;
      content = ''
        #!/bin/sh
        set -eu
        changed=0
        while :; do
          anon=$(uci show system | sed -n "s/^system\.\(@led\[[0-9]*\]\)=led$/\1/p" | head -n1)
          [ -n "$anon" ] || break
          uci delete "system.$anon"
          changed=1
        done
        if [ "$changed" -eq 1 ]; then
          uci commit system
          /etc/init.d/led restart
        fi
      '';
    }
  ];
}
