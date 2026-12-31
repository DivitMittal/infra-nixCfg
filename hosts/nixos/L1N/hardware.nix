{inputs, ...}: {
  imports = [
    inputs.nixos-hardware.nixosModules.apple-t2
  ];

  boot.initrd.availableKernelModules = ["xhci_pci" "ahci" "nvme" "usb_storage" "usbhid" "sd_mod"];
  boot.initrd.kernelModules = [];
  boot.kernelModules = ["kvm-intel"];
  boot.extraModulePackages = [];

  networking.useDHCP = false;
  networking.dhcpcd.enable = false;
}
