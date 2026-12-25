# Shared kernel hardening baseline for cloud VPS hosts (VPS0, VPS1, VPS2).
# Leading underscore keeps import-tree from auto-importing this into unrelated
# hosts; each VPS imports it explicitly.
#
# Ported from the safe subset of RGBCube/ncc's kernel-hardened module.
# Intentionally omitted:
#   - net.core.bpf_jit_enable = false: degrades/breaks eBPF paths used by
#     systemd cgroup/socket filters and modern networking.
#   - module.sig_enforce=1: blocks unsigned/out-of-tree kernel modules and
#     custom kernel builds unless signed with trusted keys.
#   - lockdown=confidentiality: restricts BPF/kernel introspection/debugging in
#     ways that can disrupt VPS operations and diagnostics.
#   - rootflags=noatime: mount policy belongs in disko/fileSystems, not here.
#   - lsm=: omitted to avoid overriding NixOS's default compiled LSM stack across
#     x86_64 (VPS1/VPS2) and aarch64 (VPS0).
{lib, ...}: {
  boot.kernel.sysctl = {
    "kernel.sysrq" = lib.mkDefault 0;
    # NixOS sets mkDefault 1 in nixos/modules/config/sysctl.nix; priority 900
    # overrides NixOS's default while letting per-host configs override normally.
    "kernel.kptr_restrict" = lib.mkOverride 900 2;
    "kernel.dmesg_restrict" = lib.mkDefault 1;
    "kernel.ftrace_enabled" = lib.mkDefault false;
    "kernel.perf_event_paranoid" = lib.mkDefault 3;
    # Keeps privileged eBPF (systemd, WireGuard/netfilter tooling) working while
    # blocking unprivileged BPF exposure.
    "kernel.unprivileged_bpf_disabled" = lib.mkDefault 1;
    "fs.protected_fifos" = lib.mkDefault 2;
    "fs.protected_regular" = lib.mkDefault 2;
    "fs.suid_dumpable" = lib.mkDefault 0;
  };

  # Append via mkAfter so host-specific params (e.g. VPS0's OCI serial console)
  # stay intact and first. `vsyscall=none` is x86_64-only and harmlessly ignored
  # on aarch64 (VPS0).
  boot.kernelParams = lib.mkAfter [
    "randomize_kstack_offset=on"
    "vsyscall=none"
    "slab_nomerge"
    "page_poison=1"
    "page_alloc.shuffle=1"
  ];

  # Keep ext4, xfs, vfat, squashfs, virtio_*, and wireguard un-blacklisted so
  # VPS disks, OCI/KVM paravirtualized hardware, qemuGuest, and exitVpn work.
  boot.blacklistedKernelModules = [
    # Obscure network protocols
    "af_802154"
    "appletalk"
    "atm"
    "ax25"
    "can"
    "dccp"
    "decnet"
    "econet"
    "ipx"
    "n-hdlc"
    "netrom"
    "p8022"
    "p8023"
    "psnap"
    "rds"
    "rose"
    "sctp"
    "tipc"
    "x25"

    # Unused/legacy filesystems and DMA interfaces
    "adfs"
    "affs"
    "befs"
    "bfs"
    "cifs"
    "cramfs"
    "efs"
    "erofs"
    "exofs"
    "f2fs"
    "freevxfs"
    "gfs2"
    "hfs"
    "hfsplus"
    "hpfs"
    "jffs2"
    "jfs"
    "ksmbd"
    "minix"
    "nfs"
    "nfsv3"
    "nfsv4"
    "nilfs2"
    "omfs"
    "qnx4"
    "qnx6"
    "sysv"
    "udf"
    "vivid"
    "firewire-core"
    "thunderbolt"
  ];
}
