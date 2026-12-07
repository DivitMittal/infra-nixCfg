# Opt in to a Windows 11 GPU VM on NixOS

`common/hosts/nixos/windows-gpu-vm.nix` is opt-in. No hosts are enabled by default. The module generates `/etc/libvirt/windows-gpu.xml` for a domain named `windows-gpu`. A NixOS rebuild does not define or start the guest, and the module does not configure guest autostart.

## Check the hardware before enabling

- Enable CPU virtualization (Intel VT-x or AMD SVM) and IOMMU (Intel VT-d or AMD-Vi) in the host firmware. Choose `iommu` based on the **host CPU platform**, not the GPU brand. The module supports x86_64 NixOS and requires hardware access to the GPU and its IOMMU group.
- Use a dedicated GPU the host can do without. Keep another GPU for the host console or test an independent way to reach the host before the first start. Do not pass through the GPU running your host desktop.
- Use `lspci -Dnnk` to identify the GPU and its associated PCI functions, such as HDMI audio. Check the full PCI addresses and inspect the IOMMU groups after rebooting into the opted-in configuration, before starting the guest:

  ```sh
  lspci -Dnnk
  ls -l /sys/kernel/iommu_groups/*/devices/
  ```

  The addresses below are examples. Check the whole group of each selected function. If a group contains a device the host needs, such as its storage or network controller, stop and choose a different slot or hardware setup. Do not blindly pass through every member of a group.

The module uses libvirt managed PCI host devices. Libvirt attempts to detach the selected devices when the VM starts and reattach them when it stops. There is no early binding or global vendor/device ID matching, so a second card of the same model is not selected by ID. Managed detach is not a safe way to take a GPU away from an active host display.

## Configure one host

Add this to the intended host's NixOS configuration, replace the example addresses and ISO path, then rebuild and reboot so the host boots with its IOMMU configuration:

```nix
virtualisation.windowsGpuVm = {
  enable = true;
  iommu = "intel"; # Required: "intel" or "amd"
  pciDevices = [ "0000:01:00.0" "0000:01:00.1" ];
  diskPath = "/var/lib/libvirt/images/windows-gpu.qcow2"; # Default
  installIso = "/var/lib/libvirt/images/windows-11.iso"; # Default: null
  memoryMiB = 8192; # Default
  vcpus = 4; # Default
};
```

Place the Windows 11 ISO where system libvirt/QEMU can read it, and make sure QEMU can access the writable disk image. Create the image before first boot if you are not reusing one. For example, run the following as a host administrator **only if the default image path does not already exist**:

```sh
sudo qemu-img create -f qcow2 /var/lib/libvirt/images/windows-gpu.qcow2 80G
```

## First boot

**Host administrator (sudo/root):** Use the system libvirt connection, not `qemu:///session`. Inspect the generated XML and confirm the PCI addresses and storage paths before defining the domain. Check the libvirt `default` NAT network, and start it manually if it is listed but inactive:

```sh
sudo virsh -c qemu:///system net-list --all
sudo virsh -c qemu:///system net-start default  # Only if inactive
```

If `default` is missing, set up the libvirt default NAT network before starting the guest. Then register and start the guest explicitly:

```sh
sudo virsh -c qemu:///system define --validate /etc/libvirt/windows-gpu.xml
sudo virsh -c qemu:///system start windows-gpu
```

**Console user:** Open the `windows-gpu` SPICE console from a viewer such as virt-manager connected to `qemu:///system`, using an account authorized for that connection. Do not run the graphical viewer as root just to get access. Use SPICE for installation instead of relying on output from the passed-through GPU. The guest uses Secure Boot UEFI and an emulated TPM 2.0 for Windows 11, with a SATA disk as the install target.

After installation, shut down Windows, set `installIso = null`, and rebuild. Then eject the ISO from the registered guest without replacing its definition:

```sh
sudo virsh -c qemu:///system change-media windows-gpu sdb --eject --config
```

Rebuilding alone does not update the registered guest. When changing settings later, use the generated XML as a reference and apply the changes to the existing definition with `virsh edit windows-gpu` over `qemu:///system`. Preserve libvirt's generated UUID, network MAC, and UEFI NVRAM and TPM configuration. Do not use the initial `define` command as an update command for an existing domain.

## Roll back safely

1. Shut down Windows normally or use `sudo virsh -c qemu:///system shutdown windows-gpu`. Check `sudo virsh -c qemu:///system domstate windows-gpu` and wait for `shut off`. If the GPU does not come back to the host, reboot with the guest left off.
2. Before disabling the module, decide whether to retain the manually defined domain. Disabling the module does not undefine it. If retiring it, back up the XML, disk, UEFI NVRAM, and TPM state while the VM is off, and save the BitLocker recovery key if encryption is enabled. If removing the definition, check `virsh help undefine` for the options that retain NVRAM and TPM state. Do not use storage-removal flags.
3. Remove the host opt-in or set `enable = false`, rebuild, and reboot if you need to undo the boot-time IOMMU configuration. If the host cannot boot normally, select the previous NixOS generation from the boot menu. A NixOS rollback does not rewind the guest disk or remove its libvirt definition.
