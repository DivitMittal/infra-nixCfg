{
  inputs,
  self,
  lib,
  ...
}: {
  imports = [
    inputs.nix-topology.flakeModule
  ];

  perSystem = _: {
    topology = {
      modules = [
        {
          networks.home = {
            name = "R1 LAN (VLAN20)";
            cidrv4 = "192.168.2.0/24";
          };

          networks.ont = {
            name = "R0 network (GN XPON ONT/router)";
            cidrv4 = "192.168.1.0/24";
          };

          networks.wsl = {
            name = "WSL Network";
            cidrv4 = "172.16.0.0/12";
          };

          networks.mobile = {
            name = "Android USB Tethering";
            cidrv4 = "10.0.0.0/8";
          };

          networks.tailnet = {
            name = "Tailscale Tailnet";
            cidrv4 = "100.64.0.0/10";
          };

          networks.internet = {
            name = "Internet";
            cidrv4 = "0.0.0.0/0";
          };

          # Lima/Colima virtual bridge networks (one per host Mac)
          networks.colima-x86 = {
            name = "Colima x86_64 Network";
            cidrv4 = "192.168.5.0/24";
          };

          networks.colima-arm = {
            name = "Colima ARM Network";
            cidrv4 = "192.168.106.0/24";
          };

          # The router is R1, the ImmortalWrt VM on T1 (hosts/nixos/T1).
          # T1 registers its self-topology node under the "router" id
          # (see hosts/nixos/T1/topology.nix's `topology.id` override
          # and the nixosConfigurations pass-through at the bottom of this
          # file). The Lenovo S100 that used to run R1 bare-metal is now
          # MON1 (hosts/nixos/MON1), the monitoring node.

          # One box: EcoNet T2122A GPON ONT on Excitel EPON. Slave bank runs
          # the unlocked vendor firmware (hosts/vendor/R0), stock on main.
          nodes.r0 = {
            name = "R0";
            deviceType = "router";
            hardware.info = "EcoNet T2122A GPON ONT on Excitel EPON. Boots the unlocked vendor firmware from its slave bank (stock T2122-V1.32EXU on main). Routed PPPoE at 192.168.1.1 from the base+2 MAC (pinned by a watchdog hook), DMZ to R1's static WAN (192.168.1.254), PPPoE relay so R1 can dial itself (`nix run .#r1-router-pppoe`), 2.4 GHz Wi-Fi AP that L1 uses. Declared by `nix run .#r0-vendor` (hosts/vendor/R0)";
            interfaces.wan = {
              network = "internet";
              type = "wan";
            };
            interfaces.lan = {
              network = "ont";
              type = "ethernet";
            };
            # R0's own Wi-Fi AP (L1 currently associates here).
            interfaces.wlan = {
              network = "ont";
              type = "wifi";
            };
          };

          # Two-switch home LAN, one flat untagged network. Port map measured
          # 2026-11-19 from S1's per-port counters (ping each host, watch
          # which port its replies arrive on).
          nodes.S1 = let
            hostPort = node: {
              network = "home";
              type = "ethernet";
              physicalConnections = [
                {
                  inherit node;
                  interface = "lan0";
                }
              ];
            };
          in {
            name = "S1";
            deviceType = "switch";
            hardware.info = "TP-Link TL-SG105E managed switch (Easy Smart, no SNMP); mgmt IP 192.168.2.2. Carries the home-lab nodes; S2 hangs off port5";
            interfaces = {
              port1 = hostPort "T3";
              # T1's router VM owns lan0 through a macvtap, so the edge
              # lands on the router node (T1's topology.id).
              port2 = hostPort "router";
              port3 = hostPort "MON1";
              port4 = hostPort "T2";
              # port5: uplink to S2, declared from S2's side.
              port5 = {
                network = "home";
                type = "ethernet";
              };
            };
          };

          # Unmanaged desktop switch for the workstations. Not monitorable;
          # its port numbers carry no meaning, only the edges do.
          nodes.S2 = {
            name = "S2";
            deviceType = "switch";
            hardware.info = "Unmanaged switch (not monitorable). Uplinked to S1 port5; carries the workstations";
            interfaces = {
              uplink = {
                network = "home";
                type = "ethernet";
                physicalConnections = [
                  {
                    node = "S1";
                    interface = "port5";
                  }
                ];
              };
              # L1's AX88179B USB-C adapter (macOS en23).
              port2 = {
                network = "home";
                type = "ethernet";
                physicalConnections = [
                  {
                    node = "L1";
                    interface = "eth0";
                  }
                ];
              };
              port3 = {
                network = "home";
                type = "ethernet";
                physicalConnections = [
                  {
                    node = "M1";
                    interface = "eth0";
                  }
                ];
              };
              port4 = {
                network = "home";
                type = "ethernet";
                physicalConnections = [
                  {
                    node = "L2-windows";
                    interface = "eth0";
                  }
                ];
              };
            };
          };

          # x86_64 MacBook — triple-boot: macOS (L1 / nix-darwin) | NixOS L1N | Windows 11
          nodes.L1 = {
            name = "L1";
            deviceType = "device";
            hardware.info = "macOS nix-darwin (x86_64) - triple-boot with L1N NixOS & Windows 11";
            # Wired into the home LAN through S2 (edge declared from S2).
            interfaces.eth0 = {
              network = "home";
              type = "ethernet";
            };
            # Also on R0's own Wi-Fi (the ISP router's network, outside the
            # home LAN).
            interfaces.en0 = {
              network = "ont";
              type = "wifi";
              physicalConnections = [
                {
                  node = "r0";
                  interface = "wlan";
                }
              ];
            };
            # Virtual bridge for the Colima x86_64 VM
            interfaces.col0 = {
              network = "colima-x86";
              type = "virtual";
              virtual = true;
            };
            # USB-C port the Audiocular Aura (D2) is plugged into. The edge is
            # declared from D2.
            interfaces.usb0 = {
              virtual = true;
              type = "virtual";
            };
          };

          # Apple Silicon MacBook — dual-boot: macOS (AS / nix-darwin) | NixOS Asahi
          nodes.ASL1 = {
            name = "ASL1";
            deviceType = "device";
            hardware.info = "macOS nix-darwin (aarch64) - dual-boot with Asahi NixOS";
            interfaces.en0 = {
              network = "home";
              type = "wifi";
              physicalConnections = [
                {
                  node = "router";
                  interface = "wlan";
                }
              ];
            };
            # Wired Ethernet; not currently cabled to either switch.
            interfaces.eth0 = {
              network = "home";
              type = "ethernet";
            };
            # Virtual bridge for the Colima ARM VM
            interfaces.col0 = {
              network = "colima-arm";
              type = "virtual";
              virtual = true;
            };
          };

          # Windows 11 boot on the x86_64 MacBook (triple-boot partner of L1 & L1N) — user: div
          # Packages + system settings: https://github.com/DivitMittal/playbooks-4-windows (Ansible)
          # TTY dotfiles (starship, fastfetch, git attrs): WSL home-manager → /mnt/c/Users/div/
          nodes.windows-host = {
            name = "Windows Host (L1)";
            deviceType = "device";
            hardware.info = "Windows 11 - triple-boot with L1 (macOS) & L1N (NixOS) — user: div | pkgs+settings: Ansible | TTY dotfiles: WSL home-manager";
            interfaces.wlan0 = {
              network = "home";
              type = "wifi";
              physicalConnections = [
                {
                  node = "router";
                  interface = "wlan";
                }
              ];
            };
            interfaces.wsl0 = {
              network = "wsl";
              type = "virtual";
              virtual = true;
            };
          };

          # L2 (NixOS desktop, dual-boot with L2-windows) registers itself
          # from hosts/nixos/L2/topology.nix.

          # Windows 11 boot on the x86_64 machine (dual-boot partner of L2 NixOS) — user: vanee
          # Managed by https://github.com/DivitMittal/playbooks-4-windows (Ansible IaC)
          nodes.L2-windows = {
            name = "Windows (L2)";
            deviceType = "device";
            hardware.info = "Windows 11 (nix-win, evaluated in L2W) - dual-boot with L2 NixOS on x86_64 hardware — user: vanee";
            # Wired into S2 (edge declared from S2); 192.168.2.6 reserved.
            interfaces.eth0 = {
              network = "home";
              type = "ethernet";
            };
            interfaces.wlan0 = {
              network = "home";
              type = "wifi";
              physicalConnections = [
                {
                  node = "router";
                  interface = "wlan";
                }
              ];
            };
            interfaces.wsl0 = {
              network = "wsl";
              type = "virtual";
              virtual = true;
            };
          };

          nodes.M1 = {
            name = "M1";
            deviceType = "device";
            hardware.info = "Android 16 phone (OnePlus 15R CPH2767, aarch64 Snapdragon 8 Gen 5) - Termux Launcher Nix edition (nix-on-droid fork); SSH on 8022 with the home-lab key";
            interfaces.wlan0 = {
              network = "home";
              type = "wifi";
            };
            # Wired over a USB-C Ethernet adapter into S2 (edge declared from S2).
            interfaces.eth0 = {
              network = "home";
              type = "ethernet";
            };
          };

          # Portable FiiO BTR13 Bluetooth DAC. It stores its own settings.
          # Usually paired to M1 over Bluetooth; USB-C in PC mode is only for
          # writing the declarative profile from L1 or ASL1
          # (home/media/music/fiio-btr13.nix). Neither link is drawn: Bluetooth
          # pairing moves, and the USB link is occasional.
          nodes.D1 = {
            name = "D1";
            deviceType = "device";
            hardware.info = "FiiO BTR13 portable Bluetooth DAC/amp (QCC5125, dual CS43131). Usually paired to M1 over Bluetooth. USB-C PC mode on L1 or ASL1 writes EQ through fiioctl. Charge protection, H/L gain, car mode and the screen timer stay on the device menu.";
            interfaces.bt0 = {
              virtual = true;
              type = "virtual";
            };
            interfaces.usb0 = {
              virtual = true;
              type = "virtual";
            };
          };

          # Wired USB DAC. Lives on L1's USB-C port, so the edge is declared
          # here rather than as a network link.
          nodes.D2 = {
            name = "D2";
            deviceType = "device";
            hardware.info = "Audiocular Aura wired USB-C DAC/amp (TTGK Technology, USB product string Audiocular-Aura; CS43131 + SGM8262, not the CS43198 Aura Pro). Permanently attached to L1, aggregated with the Mackie Onyx as In:Onyx Out:Aura. Onboard PEQ has no scriptable CLI yet, so it stays a menu/WebHID setting.";
            interfaces.usb0 = {
              virtual = true;
              type = "virtual";
              physicalConnections = [
                {
                  node = "L1";
                  interface = "usb0";
                }
              ];
            };
          };
        }
        # Pass the nixosConfigurations so topology can discover them. Only
        # those that import the nix-topology module: it reads every passed
        # config's `options.topology`, and classes without it (netboot's
        # t1-netboot, a RAM-only PXE image) abort the whole build.
        {
          nixosConfigurations =
            lib.filterAttrs (_: cfg: cfg.options ? topology) self.nixosConfigurations;
        }
      ];
    };
  };
}
