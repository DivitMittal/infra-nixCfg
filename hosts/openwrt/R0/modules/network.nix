_: let
  # R0: GX/Titanium T2122A GPON ONT (EcoNet EN7528) running the OpenWrt port
  # from github.com/itsundef/unlocked-GX-Titatnium-2122A on its slave bank.
  # The main bank is the vendor fallback. Which image is on it, and how to
  # get there, is hosts/openwrt/R0/PROCESS.md. This file is the target config.
  #
  # Role: a LAN-only dumb access point and switch. GPON/PON on OpenWrt was
  # abandoned (the econet-xpon driver never brings the fiber up), so R0 does
  # no WAN, routing, NAT, DHCP, DNS or firewalling. Everything bridges into a
  # single br-lan; R1 (the router VM on T1) is the gateway.
  #
  #   S2 <── lan2 ──────┐
  #   T1 <── lan1 ──────┤
  #                     br-lan ── phy0-ap0 (2.4 GHz), phy1-ap0 (5 GHz)
  #                     192.168.2.9 (management)
  #
  # NOTE: this config is kept for FUTURE use and is not deployed. It was built
  # for the retired GX/Titanium unit, which still has OpenWrt on its slave
  # bank. The current R0 runs vendor firmware. See hosts/openwrt/R0/PROCESS.md.
  #
  # The kit's board.d maps only lan1/lan2 (ports 3/4 have no jacks).
  lanPorts = ["lan1" "lan2"]; # lan1 cabled to T1, lan2 cabled to S2

  managementAddress = "192.168.2.9"; # free slot below R1's .100+ pool
  # The kit's default address, kept as a second address on br-lan so a
  # laptop on lan2 or the Wi-Fi with a static 192.168.1.x can always reach
  # R0, and so the first deploy (from 192.168.1.99) does not lose its
  # session and roll back.
  rescueAddress = "192.168.1.99";
  routerAddress = "192.168.2.1"; # R1
in {
  uci = {
    settings = {
      network = {
        loopback = {
          _type = "interface";
          device = "lo";
          proto = "static";
          ipaddr = "127.0.0.1";
          netmask = "255.0.0.0";
        };

        br_lan = {
          _type = "device";
          type = "bridge";
          name = "br-lan";
          ports = lanPorts;
        };
        lan = {
          _type = "interface";
          device = "br-lan";
          proto = "static";
          ipaddr = ["${managementAddress}/24" "${rescueAddress}/24"];
          gateway = routerAddress;
          dns = [routerAddress];
        };
      };

      # Belt and braces next to the disabled services below: if dnsmasq or
      # odhcpd ever start again, they still won't answer on the bridge.
      dhcp = {
        lan = {
          _type = "dhcp";
          interface = "lan";
          ignore = "1";
          dhcpv4 = "disabled";
          dhcpv6 = "disabled";
          ra = "disabled";
        };
      };
    };

    files = [
      {
        path = "/etc/nuci/reconcile.d/40-bridge-only";
        executable = true;
        content = ''
          #!/bin/sh
          set -eu
          changed=0

          # board.d generates br-lan (lan1 + lan2) as an anonymous device
          # section and br_lan above declares it again; drop the copy so the
          # named section is the only one.
          while :; do
            stock=$(uci show network | sed -n "s/^network\.\(@device\[[0-9]*\]\)\.name='br-lan'$/\1/p" | head -n1)
            [ -n "$stock" ] || break
            uci delete "network.$stock"
            changed=1
          done
          if uci -q get network.wan6 >/dev/null; then
            uci delete network.wan6
            changed=1
          fi
          if uci -q get network.wan >/dev/null; then
            uci delete network.wan
            changed=1
          fi
          if [ "$changed" -eq 1 ]; then
            uci commit network
            /etc/init.d/network reload
          fi

          # A dumb AP has nothing to filter, serve or advertise.
          for svc in firewall dnsmasq odhcpd; do
            [ -x "/etc/init.d/$svc" ] || continue
            if /etc/init.d/$svc enabled; then
              /etc/init.d/$svc disable
            fi
            /etc/init.d/$svc stop >/dev/null 2>&1 || true
          done
        '';
      }
    ];
  };
}
