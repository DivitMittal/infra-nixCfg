{inputs, ...}: {
  # The stable NVMe identity contains a serial and belongs in the private input.
  disko.devices.disk.main.device = inputs.secrets.homelab.disks.T3;
}
