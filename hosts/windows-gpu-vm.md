# Opt in to a Windows 11 VM on NixOS

`common/hosts/nixos/windows-gpu-vm.nix` is opt-in. No hosts are enabled by default. It generates `/etc/libvirt/windows-gpu.xml` for a domain named `windows-gpu`. Manual libvirt registration is the default, and neither registration mode configures guest autostart.

## Choose a hardware profile

- `virtualisation.windowsGpuVm.passthrough = true` (default) adds the selected PCI devices to the guest. Enable CPU virtualization (Intel VT-x or AMD SVM) and IOMMU (Intel VT-d or AMD-Vi) in firmware. Choose `iommu` based on the **host CPU platform**, not the GPU brand. Use an x86_64 NixOS host with a dedicated GPU the host can do without. Keep another GPU for the host console or test independent access before starting the VM. Do not pass through the GPU running the host desktop.
- `virtualisation.windowsGpuVm.passthrough = false` runs the same guest using SPICE only, without configuring IOMMU or binding PCI devices for the VM. CPU virtualization is still needed, but `iommu` and `pciDevices` are not required. Both profiles use the same disk and guest identity. They are not two separate domains.

For passthrough, use `lspci -Dnnk` to identify the GPU and its associated PCI functions, such as HDMI audio. Check the full PCI addresses and inspect the IOMMU groups after rebooting into the opted-in configuration, before starting the guest:

```sh
lspci -Dnnk
ls -l /sys/kernel/iommu_groups/*/devices/
```

Check the whole group of each selected function. If a group contains a device the host needs, such as its storage or network controller, stop and choose a different slot or hardware setup. Do not blindly pass through every member of a group.

Libvirt attempts to detach the selected PCI devices when the guest starts and reattach them when it stops. There is no early binding or global vendor/device ID matching, so another card of the same model is not selected by ID. Managed detach is not a safe way to take a GPU away from an active host display.

## Configure one host

Add this to the intended host's NixOS configuration and replace the example addresses and ISO path. Rebuild and reboot when enabling passthrough so the host boots with its IOMMU configuration. For SPICE-only, set `passthrough = false` and omit `iommu` and `pciDevices`.

```nix
virtualisation.windowsGpuVm = {
  enable = true;
  passthrough = true; # Default
  spice = true; # Default; set false after GPU display/remote access works
  machine = "q35"; # Default; pin e.g. "pc-q35-9.2" in NixVirt mode
  iommu = "intel"; # "intel" or "amd" for passthrough
  pciDevices = [ "0000:01:00.0" "0000:01:00.1" ];
  diskPath = "/var/lib/libvirt/images/windows-gpu.qcow2"; # Default
  installIso = "/var/lib/libvirt/images/windows-11.iso"; # Default: null
  memoryMiB = 8192; # Default
  vcpus = 4; # Default
};
```

Place the Windows 11 ISO where system libvirt/QEMU can read it, and make sure QEMU can access the writable disk image. Create the image before the first start if you are not reusing one. Run this as a host administrator **only if the default image path does not already exist**:

```sh
sudo qemu-img create -f qcow2 /var/lib/libvirt/images/windows-gpu.qcow2 80G
```

## Choose a registration mode

**Manual (default):** A rebuild generates the XML but does not register, update, or start the guest. For a new domain only, inspect the generated XML and validate the storage paths and any PCI addresses, then register it:

```sh
sudo virsh -c qemu:///system define --validate /etc/libvirt/windows-gpu.xml
```

For an existing domain, do not rerun the initial `define` command. Use the generated XML as a reference and apply changes with `sudo virsh -c qemu:///system edit windows-gpu`. Preserve the existing UUID, network MAC, UEFI NVRAM configuration, and TPM configuration.

**NixVirt (optional):** Add the following to the host configuration. For a new guest, use `uuidgen` and pick a unique locally administered unicast MAC address. Both are required in managed mode. Do not reuse these example values across guests.

```nix
virtualisation.windowsGpuVm.nixvirt = {
  enable = true;
  uuid = "87d28463-c792-4440-a604-0c7bc0bc0076";
  macAddress = "52:54:00:1b:72:c6";
};
```

When adopting an existing `windows-gpu`, shut it down and use `sudo virsh -c qemu:///system dumpxml --inactive windows-gpu` to read its UUID, NIC MAC, and canonicalized `<type machine='...'>` (for example `pc-q35-9.2`). Copy those values into `nixvirt.uuid`, `nixvirt.macAddress`, and `machine` rather than generating new ones or leaving `machine = "q35"`, so QEMU upgrades do not silently change the guest chipset and trigger Windows activation or BitLocker recovery. Back up its inactive XML, disk, persistent EFI variable store (UEFI NVRAM), and TPM state before adoption. If external autostart was configured, disable it first, for example with `sudo virsh -c qemu:///system autostart --disable windows-gpu` for libvirt autostart. Also disable any external service that starts the VM automatically.

NixVirt registers or updates the guest automatically on boot or switch. It does not autostart, stop, or restart the VM (`active = null`, `restart = false`). This two-profile approach and lifecycle policy are inspired by the [Valkyrie VM module in maydayv7/dotfiles](https://github.com/maydayv7/dotfiles/blob/HEAD/modules/hosts/valkyrie/_vm/default.nix).

Use managed mode only with a dedicated `qemu:///system` domain inventory. A safety preflight refuses to proceed if it finds any unrelated domain or a UUID/name mismatch. Do not create domains concurrently with NixVirt reconciliation. NixVirt does not manage storage pools or networks for this module. If registration fails, inspect `sudo journalctl -u nixvirt.service` before starting the guest.

## Start and install Windows

**Host administrator (sudo/root):** Use `qemu:///system`, not `qemu:///session`. Once the domain is registered in either mode, check the libvirt `default` NAT network. If it is missing, set it up before starting the guest. If it is listed but inactive, start it manually:

```sh
sudo virsh -c qemu:///system net-list --all
sudo virsh -c qemu:///system net-start default  # Only if inactive
sudo virsh -c qemu:///system start windows-gpu
```

Continue to use root `virsh` for guest power in both registration modes.

**Console user:** Open the `windows-gpu` SPICE console from a viewer such as virt-manager connected to `qemu:///system`, using an account authorized for that connection. Do not run the graphical viewer as root just to get access. Use SPICE for installation even in passthrough mode. The guest uses Secure Boot UEFI and an emulated TPM 2.0, with a SATA disk as the install target.

After installation, shut down Windows, set `installIso = null`, and rebuild. Once GPU drivers and a physical monitor or remote display (such as Sunshine/Moonlight) are working in passthrough mode, you can also set `spice = false` to remove the virtual VGA display and SPICE console. In managed mode, NixVirt updates the registered definition. In manual mode, the rebuild updates only the generated XML. Eject the ISO from the registered guest without replacing its definition:

```sh
sudo virsh -c qemu:///system change-media windows-gpu sdb --eject --config
```

## Switch profiles

1. Shut down Windows and wait for `sudo virsh -c qemu:///system domstate windows-gpu` to report `shut off` before changing profiles.
2. Set `passthrough` to the desired value and rebuild. Reboot if you changed boot-time IOMMU settings. Keep the disk path, UUID, MAC, and persistent EFI and TPM state unchanged.
3. In managed mode, let NixVirt apply the new definition. In manual mode, apply the changes from the generated XML with `sudo virsh -c qemu:///system edit windows-gpu`, paying particular attention to adding or removing the PCI host devices. Verify the inactive definition before starting the guest again with root `virsh`.

## Roll back safely

1. Shut down Windows normally or use `sudo virsh -c qemu:///system shutdown windows-gpu`. Check `sudo virsh -c qemu:///system domstate windows-gpu` and wait for `shut off`. If the GPU does not come back to the host, reboot with the guest left off.
2. Before disabling the module or changing registration modes, back up the inactive XML, disk, UEFI NVRAM, and TPM state while the guest is off. Save the BitLocker recovery key if encryption is enabled. Disabling the module does not undefine a manually registered guest. When moving from NixVirt to manual registration, disable NixVirt management before editing the domain and check whether its definition is still registered. If retiring the guest, check `virsh help undefine` for the options that retain NVRAM and TPM state. Do not use storage-removal flags.
3. Remove the host opt-in or set `enable = false`, rebuild, and reboot if you need to undo boot-time IOMMU configuration. If the host cannot boot normally, select the previous NixOS generation from the boot menu. A NixOS rollback does not rewind the guest disk. Check the registered definition before starting the guest again.
