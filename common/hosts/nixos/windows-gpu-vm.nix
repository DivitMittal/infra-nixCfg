{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  cfg = config.virtualisation.windowsGpuVm;
  inherit (lib) mkEnableOption mkIf mkMerge mkOption optional optionalString types;
  domainName = "windows-gpu";
  connection = "qemu:///system";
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
    passthrough = mkOption {
      type = types.bool;
      default = true;
      description = "Attach dedicated PCI devices to the guest. Disable for a SPICE-only guest with the same disk and identity.";
    };
    iommu = mkOption {
      type = types.nullOr (types.enum ["amd" "intel"]);
      default = null;
      description = "Host CPU IOMMU vendor, not the GPU vendor. Required for passthrough.";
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
    nixvirt = {
      enable = mkEnableOption "NixVirt reconciliation of this guest on a dedicated qemu:///system domain inventory";
      uuid = mkOption {
        type = types.nullOr (types.strMatching "[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");
        default = null;
        description = "Persistent guest UUID, required for NixVirt. Match the existing guest UUID when adopting.";
      };
      macAddress = mkOption {
        type = types.nullOr (types.strMatching "[0-9a-fA-F][02468aAcCeE](:[0-9a-fA-F]{2}){5}");
        default = null;
        description = "Persistent unicast guest MAC address, required for NixVirt. Match the existing guest MAC when adopting.";
      };
    };
  };

  imports = [inputs.nixvirt.nixosModules.default];

  config = mkIf cfg.enable (mkMerge [
    {
      assertions = [
        {
          assertion = pkgs.stdenv.hostPlatform.system == "x86_64-linux";
          message = "virtualisation.windowsGpuVm requires an x86_64 NixOS host.";
        }
        {
          assertion = !cfg.passthrough || cfg.iommu != null;
          message = "virtualisation.windowsGpuVm.iommu must be set to the host CPU vendor.";
        }
        {
          assertion = !cfg.passthrough || (cfg.pciDevices != [] && lib.allUnique (map lib.toLower cfg.pciDevices));
          message = "virtualisation.windowsGpuVm.pciDevices must contain unique PCI addresses and cannot be empty.";
        }
        {
          assertion = !cfg.nixvirt.enable || (cfg.nixvirt.uuid != null && cfg.nixvirt.macAddress != null);
          message = "virtualisation.windowsGpuVm.nixvirt requires a persistent uuid and macAddress.";
        }
      ];

      # AMD-Vi is enabled automatically when exposed by firmware. Do not claim
      # any GPU at boot: libvirt detaches the selected addresses at guest start.
      boot.kernelParams = optional (cfg.passthrough && cfg.iommu == "intel") "intel_iommu=on";
      boot.kernelModules = lib.optionals cfg.passthrough (
        ["vfio_pci" "vfio_iommu_type1"]
        ++ optional (cfg.iommu == "intel") "kvm_intel"
        ++ optional (cfg.iommu == "amd") "kvm_amd"
      );

      virtualisation.libvirtd = {
        enable = true;
        qemu.swtpm.enable = true;
      };

      # Also expose the definition as a reviewable artifact in manual mode.
      environment.etc."libvirt/windows-gpu.xml".text = ''
        <domain type='kvm'>
          <name>${domainName}</name>
          ${optionalString (cfg.nixvirt.uuid != null) "<uuid>${lib.toLower (toString cfg.nixvirt.uuid)}</uuid>"}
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
              ${optionalString (cfg.nixvirt.macAddress != null) "<mac address='${lib.toLower (toString cfg.nixvirt.macAddress)}'/>"}
              <source network='default'/>
              <model type='e1000e'/>
            </interface>
            <graphics type='spice' autoport='yes' listen='127.0.0.1'/>
            <video><model type='vga'/></video>
            <tpm model='tpm-crb'><backend type='emulator' version='2.0'/></tpm>
            ${optionalString cfg.passthrough (lib.concatMapStrings hostdev cfg.pciDevices)}
          </devices>
        </domain>
      '';
    }
    (mkIf cfg.nixvirt.enable {
      virtualisation.libvirt = {
        enable = true;
        package = pkgs.libvirt;
        connections.${connection}.domains = [
          {
            definition = config.environment.etc."libvirt/windows-gpu.xml".source;
            active = null;
            restart = false;
          }
        ];
      };

      # NixVirt treats a domain list as authoritative. Fail closed before it
      # can remove any other guest or replace a guest with a mismatched identity.
      systemd.services.nixvirt = {
        # Track successful activation so a changed unit is restarted on switch.
        serviceConfig.RemainAfterExit = true;
        path = [config.virtualisation.libvirtd.package];
        preStart = ''
          set -e
          expected_uuid=${lib.escapeShellArg (lib.toLower (toString cfg.nixvirt.uuid))}
          domains=$(virsh -c ${connection} list --all --uuid)
          while IFS= read -r uuid; do
            [[ -n "$uuid" ]] || continue
            if [[ "$uuid" != "$expected_uuid" ]] ||
              [[ $(virsh -c ${connection} domname "$uuid") != ${domainName} ]]; then
              echo "Refusing Windows GPU VM reconciliation: unexpected domain $uuid in ${connection}." >&2
              exit 1
            fi
          done <<< "$domains"
        '';
      };
    })
  ]);
}
