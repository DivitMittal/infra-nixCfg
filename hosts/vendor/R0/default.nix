# Declarative tcapi state for R0 on the unlocked EcoNet
# vendor firmware, booted from the slave bank (header T2122-V1.33EXU, really
# generic V1.30; see hosts/openwrt/R0/PROCESS.md). PPPoE also needs the WAN
# MAC hook (wan-mac-hook.sh, `nix run .#r0-vendor -- hook`). Not OpenWrt:
# hosts/openwrt/R0 is a separate, LAN-only future target.
#
# Shape: { "<tcapi node>" = { <attribute> = "<value>"; }; }. A node path is
# the romfile XML element path joined with `_`, e.g. <Wan><PVC0><Entry0> is
# `Wan_PVC0_Entry0`. Only the attributes listed here are managed. Everything
# else in the romfile stays whatever it is on the device.
#
# Values are the ones read from this unit's live romfile on 2026-12-11, so a
# first `nix run .#r0-vendor -- diff` should show no drift. Edit a value here,
# diff, then apply.
#
# No secrets here. Passwords, PSKs and PPPoE credentials go in
# secrets/network/R0-vendor.age (format in flake/network/vendor/r0-vendor.nix)
# and are merged in at deploy time.
#
# The romfile partition is shared by both banks. Whatever is applied here is
# also what the stock main bank loads on its next boot.
{
  # Internet PVC: routed PPPoE on the ONT itself, untagged. To have R1 dial
  # instead, switch WanMode to "Bridge", LinkMode to "linkIP", add
  # BridgeMode = "PPPoE_Bridged", and bind LAN1 = "Yes" (the port cabled to
  # T1). Do that as its own change and keep serial attached.
  Wan_PVC0_Entry0 = {
    Active = "Yes";
    ServiceList = "TR069_INTERNET";
    WanMode = "Route";
    LinkMode = "linkPPP";
    MTU = "1492";
    SRVNAME = "excitel";
    VLANMode = "UNTAG";
    NATENABLE = "Enable";
    IPVERSION = "IPv4/IPv6";
    # PPPoE relay (pppoe-relay -C br0 -S nas0_0) so a downstream router on LAN
    # can dial PPPoE through R0 while R0 stays manageable on 192.168.1.1.
    BridgeInterface = "Yes";
  };

  Lan_Entry0 = {
    IP = "192.168.1.1";
    netmask = "255.255.255.0";
  };
  Lan_Dhcp.type = "1"; # 1 = DHCP server on
  Dhcpd_Common = {
    start = "192.168.1.2";
    pool_count = "252";
    lease = "86400";
    router = "192.168.1.1";
  };

  # 2.4 GHz. Entry0/1 are the ISP SSIDs. Entry2/3 are the hidden GNXS ones.
  WLan_Common = {
    APOn = "1";
    Country = "INDIA";
    Channel = "0"; # auto
    HT_BW = "0"; # 20 MHz: distant cameras lose far fewer packets than at 40
  };
  WLan_Entry0 = {
    SSID = "Airtel_anku_8585";
    EnableSSID = "1";
    HideSSID = "0";
    AuthMode = "WPA2PSK";
    EncrypType = "AES";
  };
  WLan_Entry1 = {
    SSID = "www.excitel.com";
    EnableSSID = "1";
    HideSSID = "0";
  };
  WLan_Entry2.EnableSSID = "0";
  WLan_Entry3.EnableSSID = "0";

  # 5 GHz radio off. Only the 2.4 GHz Airtel SSID broadcasts.
  WLan11ac_Common = {
    APOn = "0";
    Country = "INDIA";
    Channel = "0";
  };
  WLan11ac_Entry0 = {
    SSID = "Airtel_anku_8585_5G";
    EnableSSID = "0";
    HideSSID = "0";
    AuthMode = "WPA2PSK";
    EncrypType = "AES";
  };
  WLan11ac_Entry1.EnableSSID = "0";
  WLan11ac_Entry2.EnableSSID = "0";
  WLan11ac_Entry3.EnableSSID = "0";

  # Management surfaces.
  #
  # Samba is the deploy transport (magic script as root). The tool refuses
  # to apply a config that turns it off.
  Samba_Entry0 = {
    Active = "Yes";
    WorkGroup = "WORKGROUP";
  };
  # Telnet on port 56090 (intentional: shell access that survives a broken
  # Samba share). LAN side only, the vendor firewall below keeps it off WAN.
  # Login with the console account (R0-vendor.age).
  Account_TelnetEntry = {
    Active = "Yes";
    telnet_active = "Yes";
    telnet_port = "56090";
  };
  Account_FtpCommon.Active = "No";
  Account_ConsoleEntry.Active = "Yes";
  # Web UI accounts. Entry0 = excitel (full menu), Entry1 = admin, Entry2 =
  # user3. Passwords live in R0-vendor.age.
  Account_Entry0 = {
    Active = "Yes";
    display_mask = "FF FF FF FF FF FF FF FF FF";
  };

  Firewall_Entry = {
    firewall_status = "1";
    spi_status = "1";
  };
  Upnpd_Entry.Active = "No";
  Timezone_Entry = {
    TZ = "GMT+05:30";
    DAYLIGHT = "Disable";
  };
  # TR-069 off: the ISP ACS can no longer push config over these settings.
  Cwmp_Entry = {
    Active = "No";
    Tr069Enable = "0";
    periodActive = "No";
  };
}
