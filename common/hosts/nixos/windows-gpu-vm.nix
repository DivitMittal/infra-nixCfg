{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.virtualisation.windowsGpuVm;
  inherit (lib) mkEnableOption mkIf mkOption optional optionalString types;
  bdfPattern = "([0-9a-fA-F]{4}):([0-9a-fA-F]{2}):([01][0-9a-fA-F])[.]([0-7])";
  escapeXml = lib.replaceStrings ["&" "<" ">" "'" "\""] ["&amp;" "&lt;" "&gt;" "&apos;" "&quot;"];
  absolutePath = types.addCheck types.str (lib.hasPrefix "/");
  hostdev = bdf: let
    parts = builtins.match bdfPattern bdf;
  in ''
    <hostdev mode='subsystem' type='pci' managed='yes'>
      <source>
        <address domain='0x${builtins.elemAt parts 0}' bus='0x${builtins.elemAt parts 1}' slot='0x${builtins.elemAt parts 2}' function='0x${builtins.elemAt parts 3}'/>
      </source>
    </hostdev>
  '';
in {
  options.virtualisation.windowsGpuVm = {
    enable = mkEnableOption "the opt-in Windows 11 libvirt VM with PCI GPU passthrough";
    iommu = mkOption {
      type = types.nullOr (types.enum ["amd" "intel"]);
      default = null;
      description = "Host CPU IOMMU vendor, not the GPU vendor. Required when enabled.";
    };
    pciDevices = mkOption {
      type = types.listOf (types.strMatching bdfPattern);
      default = [];
      example = ["0000:01:00.0" "0000:01:00.1"];
      description = "Dedicated PCI functions to assign to the guest by full PCI address, including GPU audio when present.";
    };
    diskPath = mkOption {
      type = absolutePath;
      default = "/var/lib/libvirt/images/windows-gpu.qcow2";
      description = "Absolute runtime path of an existing writable qcow2 disk image.";
    };
    installIso = mkOption {
      type = types.nullOr absolutePath;
      default = null;
      description = "Absolute runtime path of the optional Windows installer ISO.";
    };
    memoryMiB = mkOption {
      type = types.ints.positive;
      default = 8192;
      description = "Guest memory in MiB.";
    };
    vcpus = mkOption {
      type = types.ints.positive;
      default = 4;
      description = "Guest vCPU count.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.system == "x86_64-linux";
        message = "virtualisation.windowsGpuVm requires an x86_64 NixOS host.";
      }
      {
        assertion = cfg.iommu != null;
        message = "virtualisation.windowsGpuVm.iommu must be set to the host CPU vendor.";
      }
      {
        assertion = cfg.pciDevices != [] && lib.allUnique (map lib.toLower cfg.pciDevices);
        message = "virtualisation.windowsGpuVm.pciDevices must contain unique PCI addresses and cannot be empty.";
      }
    ];

    # AMD-Vi is enabled automatically when exposed by firmware. Do not claim
    # any GPU at boot: libvirt detaches the selected addresses at guest start.
    boot.kernelParams = optional (cfg.iommu == "intel") "intel_iommu=on";
    boot.kernelModules =
      ["vfio_pci" "vfio_iommu_type1"]
      ++ optional (cfg.iommu == "intel") "kvm_intel"
      ++ optional (cfg.iommu == "amd") "kvm_amd";

    virtualisation.libvirtd = {
      enable = true;
      qemu.swtpm.enable = true;
    };

    # Keep deployment separate from virsh define/start so switching a NixOS
    # generation cannot take a GPU away from the host or redefine a live VM.
    environment.etc."libvirt/windows-gpu.xml".text = ''
      <domain type='kvm'>
        <name>windows-gpu</name>
        <memory unit='MiB'>${toString cfg.memoryMiB}</memory>
        <vcpu>${toString cfg.vcpus}</vcpu>
        <os firmware='efi'>
          <type arch='x86_64' machine='q35'>hvm</type>
          <firmware>
            <feature enabled='yes' name='secure-boot'/>
            <feature enabled='yes' name='enrolled-keys'/>
          </firmware>
          ${optionalString (cfg.installIso != null) "<boot dev='cdrom'/>"}
          <boot dev='hd'/>
        </os>
        <features><acpi/><apic/><smm state='on'/></features>
        <cpu mode='host-passthrough'/>
        <clock offset='localtime'/>
        <devices>
          <emulator>/run/libvirt/nix-emulators/qemu-system-x86_64</emulator>
          <disk type='file' device='disk'>
            <driver name='qemu' type='qcow2'/>
            <source file='${escapeXml cfg.diskPath}'/>
            <target dev='sda' bus='sata'/>
          </disk>
          ${optionalString (cfg.installIso != null) ''
        <disk type='file' device='cdrom'>
          <driver name='qemu' type='raw'/>
          <source file='${escapeXml cfg.installIso}'/>
          <target dev='sdb' bus='sata'/>
          <readonly/>
        </disk>
      ''}
          <interface type='network'>
            <source network='default'/>
            <model type='e1000e'/>
          </interface>
          <graphics type='spice' autoport='yes' listen='127.0.0.1'/>
          <video><model type='vga'/></video>
          <tpm model='tpm-crb'><backend type='emulator' version='2.0'/></tpm>
          ${lib.concatMapStrings hostdev cfg.pciDevices}
        </devices>
      </domain>
    '';
  };
}
