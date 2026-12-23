# Dedicated 2.4 GHz AP ("R1") on T1's RTL8821CU USB adapter for IoT/WLED
# control and MQTT traffic; HyperHDR stays on USB Adalight.
{
  config,
  inputs,
  lib,
  ...
}: let
  iface = "r1ap0";
  deviceUnit = "sys-subsystem-net-devices-${iface}.device";
in {
  age.secrets.r1-ap = {
    # Kept at the existing secrets-repo path so decryption works without a
    # separate secrets-repo rename.
    file = inputs.infra-nixCfg-secrets + "/secrets/homelab/t1-wled-ap.age";
    mode = "0400";
  };
  age.secrets.r1-ap-dhcp-hosts = {
    file = inputs.infra-nixCfg-secrets + "/secrets/homelab/r1-ap-dhcp-hosts.age";
    owner = "dnsmasq";
  };

  # USB-port-derived interface names change when the adapter is moved.
  # This is T1's only adapter using this driver; no private MAC is needed.
  systemd.network.links."15-r1-ap" = {
    matchConfig.Driver = "rtw88_8821cu";
    linkConfig.Name = iface;
  };
  networking.networkmanager.unmanaged = ["interface-name:${iface}"];
  networking.interfaces.${iface}.useDHCP = false;
  systemd.network.networks."30-r1-ap" = {
    matchConfig.Name = iface;
    address = ["192.168.50.1/24"];
    networkConfig = {
      ConfigureWithoutCarrier = true;
    };
    linkConfig.RequiredForOnline = "no";
  };

  services.hostapd = {
    enable = true;
    radios.${iface} = {
      band = "2g";
      # Channel 6 is heavily congested in the room; channel 1 is ~26 dB quieter.
      channel = 1;
      # Unset (world) regdomain caps TX and marks channels passive.
      countryCode = "IN";
      # Keep the verified 20 MHz channel width for ESP32 clients.
      wifi4.capabilities = [];
      # Disable Wi-Fi 5 (802.11ac/VHT); nixpkgs enables it by default even on 2.4 GHz.
      wifi5.enable = false;
      settings = {
        # 802.11h (DFS/TPC) is 5 GHz only; nixpkgs enables it whenever countryCode is set.
        ieee80211h = lib.mkForce false;
      };
      networks.${iface} = {
        ssid = "R1";
        authentication = {
          # Match the WPA2-PSK/CCMP mode verified by the runtime AP trial.
          mode = "wpa2-sha1";
          wpaPasswordFile = config.age.secrets.r1-ap.path; # ggignore: runtime path, not a password
        };
        settings = {
          # nixpkgs's wpa2-sha1 preset sets ieee80211w = 1 unconditionally;
          # keep PMF disabled for ESP32 compatibility.
          ieee80211w = lib.mkForce 0;
          # Unused with wpa2-sha1; nixpkgs sets it to 1 by default.
          sae_require_mfp = 0;
          # rtw88_8821cu misreports TX status in AP mode, so hostapd treats
          # delivered frames as lost and kicks ESP32 clients mid-handshake.
          disassoc_low_ack = 0;
          skip_inactivity_poll = 1;
        };
      };
    };
  };

  # Disable Bluetooth on T1 to avoid 2.4 GHz coexistence overhead on the
  # single-radio rtw88_8821cu combo dongle (hci0).
  hardware.bluetooth.enable = lib.mkForce false;
  # The USB adapter can disappear and return without rebooting the host, and
  # udev can finish renaming it to r1ap0 after network.target. nixpkgs's
  # hostapd unit already sets after/bindsTo on deviceUnit; mirror that on
  # dnsmasq (used only for r1ap0 DHCP) and wire wantedBy on both so they wait
  # for r1ap0 and restart with it.
  systemd.services = {
    hostapd.wantedBy = [deviceUnit];
    dnsmasq = {
      after = [deviceUnit];
      bindsTo = [deviceUnit];
      wantedBy = [deviceUnit];
    };
  };

  services.dnsmasq = {
    enable = true;
    resolveLocalQueries = false;
    settings = {
      interface = iface;
      bind-dynamic = true;
      except-interface = "lo";
      # R1's dnsmasq ignores queries from outside its own LAN subnet, so clients
      # here ask T1, which forwards from its LAN address.
      no-resolv = true;
      server = ["192.168.2.1"];
      dhcp-range = ["192.168.50.20,192.168.50.99,255.255.255.0,12h"];
      # Reserves 192.168.50.99 for WLED, where Home Assistant reads its sensors.
      dhcp-hostsfile = config.age.secrets.r1-ap-dhcp-hosts.path;
      dhcp-option = [
        "option:router,192.168.50.1"
        "option:dns-server,192.168.50.1"
      ];
    };
  };
  networking.firewall.interfaces.${iface} = {
    allowedTCPPorts = [53];
    allowedUDPPorts = [53 67];
  };
  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;
}
