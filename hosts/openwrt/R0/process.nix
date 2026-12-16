# Declarative record of R0's flash layout and the path back to the config in
# this directory. Read PROCESS.md before acting. This file is not a module
# and is not imported by the flake.
#
# R0 is now the second EcoNet T2122A unit, booted from
# its slave bank on the unlocked vendor image (`current` below). The first
# unit, the GX/Titanium, is retired and holds OpenWrt
# (`titanium` below). modules/ is the LAN-only OpenWrt config for future use
# and is not deployed anywhere. Flash map and flag data apply to both units.
# MACs and GPON serials are private: `_wan` in secrets/network/R0-vendor.age.
{
  hardware = {
    name = "R0";
    model = "GX Titanium T2122A";
    soc = "EcoNet EN7528";
    role = "LAN-only dumb AP + switch (no WAN/GPON)";
    wan = "none (GPON abandoned on OpenWrt)";
    lanJacks = ["lan1" "lan2"];
    radios = {
      "2g" = "MT7603";
      "5g" = "MT7663";
    };
  };

  # Absolute flash offsets from the OpenWrt DTS. The vendor image numbers
  # the same regions differently (tclinux is mtd4 there, tclinux_slave mtd7).
  # Match on the label or the offset, never on the mtd index alone.
  partitions = {
    bootloader = {
      offset = "0x0";
      size = "0x40000";
    };
    romfile = {
      offset = "0x40000";
      size = "0x40000";
    };
    tclinux = {
      offset = "0x80000";
      size = "0x1900000";
      role = "main bank";
    };
    tclinux_slave = {
      offset = "0x1980000";
      size = "0x1900000";
      role = "slave bank";
    };
    reservearea = {
      offset = "0xddc0000";
      size = "0x240000";
      # Byte 0 of the 128 KiB erase block at this offset inside the partition.
      bootFlagOffset = 2097152;
    };
  };

  # Byte 0 of the boot-flag block. 0x31 selects the slave bank. 0x30, and the
  # bootloader word written by `memwl 80001000 30ffffff` (bytes ff ff ff 30),
  # select the main bank. Clearing bit 0 (0x31 -> 0x30) does not need an
  # erase. Setting bit 0 does.
  bootFlag = {
    main = "0x30";
    slave = "0x31";
    images = {
      slave = "firmware/flagsec.bin";
      main = "firmware/flagsec_main.bin";
    };
  };

  kit = {
    url = "https://github.com/itsundef/unlocked-GX-Titatnium-2122A";
    local = "~/Downloads/router/unlocked-t2122a";
    toolkit = "~/Downloads/router/gx-t2122a-toolkit";
    images = {
      openwrtSlave = {
        path = "firmware/openwrt-titanium-slave-le.trx";
        sha256 = "40464cce077f5cfbaf8683cbacf3ae0f3c8c7d89ca1d40b1dc0e7e219e765c30";
        header = "HDR2 / OpenWrt-r0-cbe55";
      };
      flagsecSlave = {
        path = "firmware/flagsec.bin";
        sha256 = "cc1d960c0c8319968c97f3033607212ac7a4bed678a2e8082b46e8314054c396";
        firstByte = "0x31";
      };
      flagsecMain = {
        path = "firmware/flagsec_main.bin";
        sha256 = "257abb5ab91a2729d64f473fe809bc4ff70610f08d9ca71361d092068c3bf8b7";
        firstByte = "0x30";
      };
      overlay = {
        path = "tools/rootfs_data.ubifs";
        sha256 = "4ebb606d57975061121e413c81c806fffc7b8d2560eda85d7ac4a3c4e0dc98bd";
        volume = "rootfs_data";
        ubi = "ubi0";
        attach = "opt0"; # OpenWrt mtd name. The index is not stable.
        note = "Empty UBIFS, already written on this unit. ubimkvol only when ubinfo shows opt0 with no rootfs_data volume.";
      };
    };
  };

  # Titanium unit, taken before any change. Its romfile is
  # secrets/network/R0-romfile.cfg.age.
  preChangeDump = {
    dir = "~/Downloads/router/R0-backups/20261209/flash_backup";
    main = {
      file = "mtd4_tclinux.bin";
      sha256 = "ce29cea7cfa829db34eaf5ad889edeea031f81073c4caf154ecea980ff71713a";
      image = "T2122-EPU_1.0";
      size = 26214400;
    };
    slave = {
      file = "mtd7_tclinux_slave.bin";
      sha256 = "86a8aa4a0ef50ef9476ecb761f0b8055ab05052a44d7869c621ae5b65e163c64";
      image = "T2122-V1.32EXU";
      size = 26214400;
    };
    romfile = {
      file = "mtd1_romfile.bin";
      sha256 = "dae6ed10f35491e9a1da1a6e2e2573f2dbf3b9a4c17c3cd4a272622389e9d940";
    };
    bootloader = {
      file = "mtd0_bootloader.bin";
      sha256 = "617a947bde054f3ecba5f704cea0d092753242545ce9d0b3f6fef5b507700073";
      macOffset = "0x3fe48"; # 6 bytes, base MAC. Index 7 is gmac0.
    };
  };

  # Taken 2026-12-11 from the CURRENT unit, before the
  # unlocked image went onto its slave. mtd4 there reads T2122-EPU_1.0 in
  # its header (what the web updater left); main was later restored to
  # stock V1.32EXU. Its romfile XML is also R0-romfile-current.cfg.age in
  # infra-nixCfg-secrets (R0-romfile.cfg.age is the Titanium's).
  currentDump = {
    dir = "~/Downloads/router/R0-backups/20261211-*/flash_backup";
    sums = "SHA256SUMS";
    main = {
      file = "mtd4_tclinux.bin";
      sha256Prefix = "f144333899b1b7c2";
    };
    slave.file = "mtd7_tclinux_slave.bin";
    romfile.file = "mtd1_romfile.bin";
    bootloader.file = "mtd0_bootloader.bin";
    reservearea.file = "mtd11_reservearea.bin";
  };

  # Checked live on 2026-12-15 over telnet/Samba.
  current = {
    identity = "_wan in secrets/network/R0-vendor.age";
    bootFlag = "0x31";
    booted = "slave";
    main = "stock Excitel T2122-V1.32EXU";
    slave = "unlocked, header T2122-V1.33EXU, fwver T2122-V1.30 (generic build)";
    uplink = "EPON, LLID 0 registered";
    wan = {
      mode = "routed PPPoE + pppoe-relay (BridgeInterface)";
      service = "excitel";
      mtu = 1492;
      # Excitel binds the account to stock's base + 2. The unlocked build
      # does not; hosts/vendor/R0/wan-mac-hook.sh pins it (rerun after boot).
      pppMac = "base + 2 (_wan.ppp_mac)";
      pppIf = "nas0_0";
      voiceMac = "base + 3 (_wan.voice_mac)";
      voiceIf = "nas3_0";
      rejectedOffsets = ["base" "+1" "+3" "previous unit +1"];
      sessionsPerAccount = 1;
      hook = "nix run .#r0-vendor -- hook";
    };
    management = {
      samba = "\\\\192.168.1.1\\Samba_Share";
      telnetPort = 56090;
      config = "hosts/vendor/R0 (nix run .#r0-vendor)";
      smbConfRecovery = "tcapi commit Samba_Entry0";
    };
    backup = "currentDump";
  };

  # Previous unit, observed 2026-12-10 after the flag was set back to main.
  titanium = {
    identity = "_wan.previous_unit in secrets/network/R0-vendor.age";
    bootFlag = "0x30";
    booted = "main";
    main = "unlocked T2122-V1.33EXU";
    slave = "OpenWrt SNAPSHOT r0-cbe5592, overlay provisioned";
    # Leftover on the OpenWrt overlay from bringing the fiber up by hand.
    # The LAN-only modules in this directory replace it on the next nuci
    # deploy (if the config is ever deployed).
    openwrtUciLeftover = [
      "econet-xpon.identity filled from the pre-change romfile"
      "network.wan proto=pppoe device=ponwan0"
    ];
    uplink = "GPON never came up on OpenWrt: pon RX 0, XPON MAC Mode Error";
    deployed = false; # modules/ not applied; OpenWrt bank is unused
  };

  # Where a new agent reads identity. Values stay in the age files and the
  # dump. Do not copy them into this repo. GPON identity is no longer part of
  # the config (R0 is LAN-only).
  identity = {
    wanMac = "6 bytes at bootloader offset 0x3fe48 (base MAC)";
    vendorSecrets = "secrets/network/R0-vendor.age";
    ageFiles = [
      "secrets/network/R0.age"
      "secrets/network/R0-wifi-psk.age"
    ];
  };

  access = {
    usbEthernet = "en23"; # AX88179B, manual 192.168.1.100/24 when attached to R0
    serial = "/dev/cu.usbserial-5C991001281";
    baud = 115200;
    vendor = {
      http = "http://192.168.1.1/cgi-bin/login.asp";
      samba = "\\\\192.168.1.1\\Samba_Share";
      # The running unlocked image uses /userfs/romfile_f.cfg, the generic
      # V1.30 account table from the kit's ACCESS-RECOVERY.md. The Excitel
      # accounts in the pre-change romfile dump are not the live web logins.
      accountFile = "/userfs/romfile_f.cfg";
    };
    openwrt = {
      firstBoot = "ssh root@192.168.1.1"; # empty root password until R0.age is applied
      afterDeploy = "ssh root@192.168.2.9";
      rescue = "192.168.1.99";
      # macOS has no setsid. An askpass that prints an empty line, with
      # SSH_ASKPASS_REQUIRE=force, is what answered dropbear.
      emptyPassword = "SSH_ASKPASS_REQUIRE=force";
    };
    # en7571 prints on the serial console a few times a second and corrupts
    # typed commands. Silence it, or use SSH.
    serialNoise = "dmesg -n 1";
    # A failed ARP installs a reject host route (flags UHRLWI) for
    # 192.168.1.1. Delete that route before retrying. Do not route
    # 192.168.1.0/24 via R1 (192.168.2.1).
    reachability = "on-link via en23, source 192.168.1.100/24";
  };

  # Shapes that were run, or that the kit runs. Partition arguments are
  # labels. OpenWrt's mtd is a different tool from the vendor one, and a
  # full bank write from the OpenWrt userspace has not been run on this unit.
  mtd = {
    vendor = {
      bin = "/userfs/bin/mtd";
      write = "-f write FILE SIZE 0 PARTITION";
      read = "readflash FILE LENGTH OFFSET PARTITION";
      flagErase = "erasesector 2097152 reservearea";
      flagWrite = "writeflash FLAG 131072 2097152 reservearea";
    };
    openwrt = {
      flagWrite = "mtd -f -p 2097152 write FLAG reservearea";
    };
  };

  deploy = {
    app = "nix run .#r0-ont";
    beforeThisConfig = "root@192.168.1.1";
    firstDeployOfThisConfig = "root@192.168.1.99";
    after = "root@192.168.2.9";
    sshIdentity = "$HOME/.ssh/github/id_ed25519"; # OPENWRT_SSH_IDENTITY overrides
    ageIdentity = "$HOME/.ssh/agenix/id_mlkem";
    record = "nix eval .#r0OntProcess --json";
  };
}
