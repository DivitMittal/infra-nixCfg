{
  lib,
  wanMode,
  homelab,
  ...
}: let
  inherit (lib.lists) range optionals;
  inherit (lib.strings) fixedWidthString;
  inherit (lib.attrsets) listToAttrs nameValuePair;

  # Two WAN modes (flake/network/openwrt/openwrt-r1.nix builds both):
  #   "dmz"   — default. R0 (the ISP router) stays in router mode and
  #             DMZ-forwards everything to this router's static WAN address.
  #   "pppoe" — R0 in bridge mode; this router dials two PPPoE lines itself
  #             and balances them with mwan3.
  isPppoe = wanMode == "pppoe";

  # Guest-internal virtio-net naming follows PCI enumeration order, and
  # hosts/nixos/T1/router-vm.nix attaches the LAN macvtap first, so:
  #   eth0 = LAN downlink, already br-lan's port in the stock image.
  #   eth1 = WAN uplink.
  # Adjust if `ip link` inside the booted guest disagrees.
  wanDevice = "eth1";

  # Home LAN, taken over from the old bare-metal R1 config.
  # Also baked into the image (flake/network/openwrt/openwrt-images.nix), because a stock
  # image's 192.168.1.1 LAN would collide with R0's subnet in DMZ mode.
  lanAddress = "192.168.2.1";

  # Loopback, the LAN bridge on eth0 and the LAN itself: what the stock image
  # would generate, declared so nothing depends on it.
  baseNetwork = {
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
      ports = ["eth0"];
    };
    lan = {
      _type = "interface";
      device = "br-lan";
      proto = "static";
      ipaddr = lanAddress;
      netmask = "255.255.255.0";
      ip6assign = "60";
    };
  };

  # DMZ mode: the address R0 forwards to. Same values the old bare-metal R1
  # used behind the same R0. Set R0's DMZ host to this address.
  dmzWan = {
    _type = "interface";
    device = wanDevice;
    proto = "static";
    ipaddr = "192.168.1.254";
    netmask = "255.255.255.0";
    gateway = "192.168.1.1";
    metric = "10";
    # R0 dials PPPoE upstream, so the path MTU past it is 1492 (measured:
    # 1464-byte DF pings + 28 header bytes pass, 1465 fail). At the default
    # 1500, fw4's mtu_fix clamps MSS to 1460 and servers that ignore ICMP
    # frag-needed (e.g. proxion.in) stall on full-size TLS records. 1492
    # makes mtu_fix clamp to 1452. DMZ only: in PPPoE mode eth1 must stay
    # 1500 to carry 1492-byte PPP frames.
    mtu = "1492";
    dns = [
      "192.168.1.1"
      "1.1.1.1"
    ];
  };

  # ── PPPoE mode ─────────────────────────────────────────────────────────
  # kmod-macvlan MAC-VLAN devices on top of the WAN device, one pppoe
  # interface per line, load-balanced via mwan3. See hosts/README.md.
  pppoeLines = 2;
  lineNums = range 1 pppoeLines;

  # Locally-administered unicast MACs, distinct per line so the ISP's PPPoE
  # session tracking treats each line as a separate client.
  macFor = n: "02:00:00:00:00:${fixedWidthString 2 "0" (toString n)}";

  wanmvName = n: "wanmv${toString n}";
  wanName = n: "wan${toString n}";

  wanmvDevices = listToAttrs (map (
      n:
        nameValuePair (wanmvName n) {
          _type = "device";
          type = "macvlan";
          ifname = wanDevice;
          name = wanmvName n;
          macaddr = macFor n;
        }
    )
    lineNums);

  wanInterfaces = listToAttrs (map (
      n:
        nameValuePair (wanName n) {
          _type = "interface";
          proto = "pppoe";
          device = wanmvName n;
          ipv6 = "auto";
          # Distinct per uplink, as mwan3 requires.
          metric = toString (10 + n);
          # Placeholders only. wan-credentials.nix overwrites them with the
          # real per-line login, injected at deploy time from
          # infra-nixCfg-secrets.
          username = "CHANGEME-line${toString n}-username";
          password = "CHANGEME-line${toString n}-password";
        }
    )
    lineNums);

  # ── Phone tethering (both always declared, in both modes) ──────────────
  # Either one, or both at once, joins mwan3 next to the primary WAN(s):
  # balanced for extra throughput, and the survivor when R0 / the line is
  # down. An absent phone just leaves its interface down, and mwan3 ignores
  # it. See hosts/README.md, "Phone tethering".
  #
  #   phone_eth: phone with Ethernet tethering on any S1/S2 port. eth2 is a
  #     dedicated guest NIC on the LAN wire (phone-mvtap in
  #     hosts/nixos/T1/router-vm.nix) that DHCPs from the phone.
  #   phone_usb: phone with USB tethering in T1's front USB 3.0 port, passed
  #     through to the guest. Android shows up as RNDIS or NCM, both usb0.
  phoneEthDevice = "eth2";
  # Must match phone-mvtap's MACAddress in hosts/nixos/T1/router-vm.nix.
  phoneEthMac = "02:00:00:00:01:01";
  phoneUsbDevice = "usb0";

  phoneInterfaces = {
    phone_eth = {
      _type = "interface";
      device = phoneEthDevice;
      proto = "dhcp";
      # mwan3 needs a distinct routing metric per uplink; the primaries
      # use 10-12.
      metric = "20";
      peerdns = "0";
    };
    phone_usb = {
      _type = "interface";
      device = phoneUsbDevice;
      proto = "dhcp";
      metric = "30";
      peerdns = "0";
    };
  };

  # mwan3 sees every uplink the same way: name, routing metric, mwan3 weight.
  primaryWans =
    if isPppoe
    then map wanName lineNums
    else ["wan"];
  wans =
    map (name: {
      inherit name;
      metric = "1";
      weight = "3";
    })
    primaryWans
    ++ [
      {
        name = "phone_eth";
        metric = "2";
        weight = "2";
      }
      {
        name = "phone_usb";
        metric = "2";
        weight = "2";
      }
    ];
  wanMember = w: "${w.name}_m${w.metric}_w${w.weight}";
  # mwan3 never picks a higher-metric member while a lower one is online.
  balancedMember = w: "${w.name}_m1_w${w.weight}";

  mwan3Interfaces = listToAttrs (map (
      w:
        nameValuePair w.name {
          _type = "interface";
          enabled = "1";
          family = "ipv4";
          # Probe real hosts *through* the link: in DMZ mode the static WAN
          # stays "up" while R0 or the fibre is down, so only these detect it.
          track_ip = ["1.1.1.1" "8.8.8.8" "9.9.9.9"];
          reliability = "1";
          count = "1";
          timeout = "2";
          interval = "5";
          down = "3";
          up = "3";
        }
    )
    wans);

  mwan3Members =
    listToAttrs (map (
        w:
          nameValuePair (balancedMember w) {
            _type = "member";
            interface = w.name;
            metric = "1";
            inherit (w) weight;
          }
      )
      wans)
    // listToAttrs (map (
        w:
          nameValuePair (wanMember w) {
            _type = "member";
            interface = w.name;
            inherit (w) metric weight;
          }
      )
      wans);
in {
  uci = {
    packages =
      [
        "mwan3"
        "luci-app-mwan3"
        # USB tethering (Android RNDIS / NCM, some CDC-ECM phones).
        "kmod-usb3"
        "kmod-usb-net-rndis"
        "kmod-usb-net-cdc-ncm"
        "kmod-usb-net-cdc-ether"
      ]
      ++ optionals isPppoe [
        "kmod-macvlan"
        "kmod-pppoe"
        "ppp-mod-pppoe"
      ];

    settings =
      {
        # The whole network config is declared here rather than
        # editing stock sections: a deploy must not depend on what the image
        # happened to generate (an earlier one left this router with no
        # `lan` section at all).
        network =
          baseNetwork
          // phoneInterfaces
          // (
            if isPppoe
            then wanmvDevices // wanInterfaces
            else {wan = dmzWan;}
          );

        # Static leases carried over from the old bare-metal R1, below the stock .100+ dynamic pool.
        dhcp =
          {
            # Declare the serving interface as well as its reservations: a
            # running dnsmasq without this section only answers DNS queries.
            lan = {
              _type = "dhcp";
              interface = "lan";
              start = "100";
              limit = "100";
              leasetime = "12h";
              ignore = "0";
              dhcpv4 = "server";
              dhcpv6 = "disabled";
              ra = "disabled";
            };
            wan = {
              _type = "dhcp";
              interface = "wan";
              ignore = "1";
            };
            # eth2 shares the LAN wire, so without this our own dnsmasq would
            # answer its DHCP requests and race the phone.
            phone_eth_nic = {
              _type = "host";
              name = "phone-eth-wan";
              mac = phoneEthMac;
              ip = "ignore";
            };
            S1 = {
              _type = "host";
              name = "S1";
              mac = homelab.macs.S1;
              ip = "192.168.2.2";
            };
            usb_eth = {
              _type = "host";
              name = "usb-eth";
              mac = homelab.macs.usb-eth;
              ip = "192.168.2.4";
            };
            # Fixed so the monitoring node's address doesn't move with each
            # lease; MON1's dashboards are bookmarked by IP.
            MON1 = {
              _type = "host";
              name = "MON1";
              mac = homelab.macs.MON1;
              ip = "192.168.2.5";
            };
            # Wired workstations on S2, fixed so SSH aliases stay valid.
            L2 = {
              _type = "host";
              name = "L2";
              mac = homelab.macs.L2-eth;
              ip = "192.168.2.6";
            };
            M1 = {
              _type = "host";
              name = "M1";
              mac = homelab.macs.M1-eth;
              ip = "192.168.2.7";
            };
            # Fixed because CI and the home-lab hosts reach its attic cache by
            # address (hosts/nixos/T3/attic.nix); everything else uses T3.lan.
            T3 = {
              _type = "host";
              name = "T3";
              mac = homelab.macs.T3-eth;
              ip = "192.168.2.8";
            };
            # Preserve the compute worker's current address across renewals.
            T2 = {
              _type = "host";
              name = "T2";
              mac = homelab.macs.T2;
              ip = "192.168.2.171";
            };
          }
          # lab.qezta.com: private homelab names, answered only by this dnsmasq
          # (LAN clients directly, tailnet clients via split DNS in
          # network/tailscale/personal.nix). Never published in the public
          # qezta.com zone, so the Qezta repos stay homelab-free. Roaming
          # tailnet nodes get their 100.x address; the rest their LAN lease.
          // lib.mapAttrs' (host: ip:
            lib.nameValuePair "lab_${host}" {
              _type = "domain";
              name = "${lib.toLower host}.lab.qezta.com";
              inherit ip;
            }) {
            S1 = "192.168.2.2";
            T1 = "192.168.2.3";
            MON1 = "192.168.2.5";
            L2 = "192.168.2.6";
            T3 = "192.168.2.8";
            T2 = "192.168.2.171";
            router = lanAddress;
            L1 = "100.91.158.24";
            M1 = "100.112.187.10";
          };
      }
      // {
        # Every uplink that is up shares the load (balanced), so a plugged-in
        # phone adds throughput and is all that's left when R0 is down.
        # Switch default_rule to "failover" to keep the phones idle as pure
        # backups. Per-connection balancing: a single download stays on one
        # link, many parallel ones spread. See hosts/README.md.
        mwan3 =
          mwan3Interfaces
          // mwan3Members
          // {
            balanced = {
              _type = "policy";
              use_member = map balancedMember wans;
              last_resort = "unreachable";
            };
            failover = {
              _type = "policy";
              use_member = map wanMember wans;
              last_resort = "unreachable";
            };

            # Keep the LAN and RFC1918 nets out of the WAN policies.
            lan_local = {
              _type = "rule";
              dest_ip = "192.168.0.0/16";
              use_policy = "default";
            };
            default_rule = {
              _type = "rule";
              dest_ip = "0.0.0.0/0";
              use_policy = "balanced";
            };
          };
      };

    # Cleanup of stock sections that may or may not exist, so it can't be
    # rawUci (those lines run verbatim under `set -e` and may not contain
    # shell metacharacters). Each step checks first, so the hook is
    # idempotent across deploys. Assumes the stock lan=0, wan=1 firewall
    # zone order.
    files = [
      {
        path = "/etc/nuci/reconcile.d/40-stock-wan";
        executable = true;
        content = ''
          #!/bin/sh
          set -eu
          changed_net=0
          changed_fw=0

          drop_section() {
            if uci -q get "network.$1" >/dev/null; then
              uci delete "network.$1"
              changed_net=1
            fi
          }
          zone_has() {
            uci -q get firewall.@zone[1].network | tr ' ' '\n' | grep -qx "$1"
          }
          zone_del() {
            if zone_has "$1"; then
              uci del_list firewall.@zone[1].network="$1"
              changed_fw=1
            fi
          }
          zone_add() {
            if ! zone_has "$1"; then
              uci add_list firewall.@zone[1].network="$1"
              changed_fw=1
            fi
          }

          # The stock image defines br-lan as an anonymous device section;
          # br_lan above declares it again, so drop the anonymous copy.
          while :; do
            stock=$(uci show network | sed -n "s/^network\.\(@device\[[0-9]*\]\)\.name='br-lan'$/\1/p" | head -n1)
            [ -n "$stock" ] || break
            uci delete "network.$stock"
            changed_net=1
          done

          # IPv6 from R0 isn't routed to a DMZ host, and PPPoE brings its
          # own, so the stock DHCPv6 client goes in both modes.
          drop_section wan6
          zone_del wan6
          ${lib.optionalString isPppoe ''
            # The PPPoE lines replace the stock DHCP `wan` on eth1.
            drop_section wan
            zone_del wan
            ${lib.concatMapStringsSep "\n" (n: "zone_add ${wanName n}") lineNums}
          ''}
          # Tethered phones are WANs too: NAT and the wan zone's input policy.
          zone_add phone_eth
          zone_add phone_usb
          if [ "$changed_net" -eq 1 ]; then uci commit network; fi
          if [ "$changed_fw" -eq 1 ]; then uci commit firewall; fi
          if [ "$changed_net" -eq 1 ] || [ "$changed_fw" -eq 1 ]; then
            /etc/init.d/network reload
            /etc/init.d/firewall reload
          fi
        '';
      }
    ];
  };
}
