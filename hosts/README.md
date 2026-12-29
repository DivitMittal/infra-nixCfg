# Hosts Directory

Per-host configuration inventory for the fleet. Each platform directory
contains an `enum.nix` that enumerates the platform's hosts via `mkCfg`, plus
one subdirectory per host.

For hosts with a spare GPU and working IOMMU isolation, see
[Windows 11 GPU passthrough](windows-gpu-vm.md).

## Structure

```
hosts/
├── darwin/                     # macOS (nix-darwin)
│   ├── enum.nix
│   ├── L1/                     # x86_64-darwin workstation
│   └── ASL1/                   # aarch64-darwin workstation
├── nixos/                      # NixOS systems
│   ├── enum.nix
│   ├── L2/                     # x86_64-linux desktop
│   ├── _homelab/               # shared by T1/T2/T3/MON1 (base.nix, t640.nix)
│   ├── T1/                     # x86_64-linux HP t640 — edge router (ImmortalWrt VM)
│   ├── L1N/                    # x86_64-linux NixOS on L1 (T2-chip MacBook)
│   ├── T2/                     # x86_64-linux HP t640 — GUI + AI agent runner
│   ├── T3/                     # x86_64-linux HP t640 — home-lab services
│   ├── MON1/                   # x86_64-linux Lenovo S100 — monitoring
│   ├── ASL1N/                  # aarch64-linux on ASL1
│   ├── colima/                 # x86_64-linux VM
│   ├── VPS0/                   # aarch64-linux Oracle A1 Flex VPS (Mumbai)
│   ├── VPS1/                   # x86_64-linux VPS (Mumbai)
│   ├── VPS2/                   # x86_64-linux VPS (Germany)
│   └── WSL/                    # x86_64-linux WSL2
├── droid/                      # Android (nix-on-droid)
│   ├── enum.nix
│   └── M1/                     # aarch64-linux Android
├── iso/                        # ISO builds (NixOS install media)
│   ├── enum.nix
│   ├── iso/                    # x86_64-linux vanilla
│   ├── l1n-iso/                # x86_64-linux installer for L1N (apple-t2)
│   └── as-iso/                 # aarch64-linux Apple Silicon
├── netboot/                    # PXE/TFTP netboot images (RAM-resident, minimal)
│   ├── enum.nix
│   └── t1-netboot/              # x86_64-linux — facter report + install source for T1
├── openwrt/                    # OpenWrt configurations: R1 (router VM on T1), R0 (LAN-only AP/switch)
│   ├── enum.nix
│   └── R1/                     # router: ImmortalWrt VM guest running on T1 (hosts/nixos/T1/router-vm.nix)
│       ├── default.nix         # primary configuration
│       └── modules/            # auto-imported UCI modules
├── switch/                     # Terraform-managed (terranix) switches
│   ├── enum.nix
│   └── S1/                      # TP-Link TL-SG105E, mgmt 192.168.2.2
│       └── default.nix         # terranix module (VLANs, PVIDs, ...)
└── cloud/                      # Terraform-managed (terranix) cloud VPS orders
    ├── enum.nix
    ├── VPS0/                   # Oracle Cloud A1 Flex (oci_core_instance)
    └── VPS1/                   # OVH VPS in Mumbai/YNM (ovh_vps order)
```

## Cloud Configurations (terranix)

`hosts/cloud/` holds terranix modules that _commission_ the VPSes through the
provider APIs, before there is a host to configure. They are registered in
`hosts/cloud/enum.nix` under `flake.cloudConfigurations.<name>` and compiled to
`config.tf.json` by `flake/network/cloud.nix`, which also exposes one app per
VPS. Each app decrypts the provider credentials from `secrets` at run time with
`~/.ssh/agenix/id_mlkem` (override with `CLOUD_AGE_IDENTITY`), uses the
provider build from nixpkgs, so there is no `init` step, and keeps state in
`$XDG_STATE_HOME/infra-nixCfg/tofu/cloud-<name>`.

```bash
nix run .#cloud-VPS0 -- plan                              # OCI; defaults cover this tenancy
nix run .#cloud-VPS0 -- apply                             # creates what the saved plan shows
nix run .#cloud-VPS1 -- plan -var='ovh_subsidiary=IE'     # OVH; apply orders real, billed hardware
```

The apps read `secrets/cloud/oci-api-key.age` and
`secrets/cloud/ovh-{application-key,application-secret,consumer-key}.age`,
which have to exist in `secrets` first. OVH's consumer key is minted by hand
(createApp, then the token wizard); OpenTofu can't do that step.

This only orders the machine. A rebuilt VPS0 gets a new address, MAC and boot
volume, so before the install update `network.vps.VPS0.address`,
`homelab.macs.VPS0` (both printed by `apply`) and `homelab.disks.VPS0`
(`ls -l /dev/disk/by-id` on the host) in `secrets`. Then install through
`bootstrap-remote`, see [Remote NixOS Bootstrap](#remote-nixos-bootstrap).

## Switch Configurations (terranix)

`hosts/switch/` holds plain-attrset terranix modules for switches that don't
run OpenWrt/NixOS but expose a Terraform-manageable API — currently S1, a
TP-Link Easy Smart switch managed via
[terraform-provider-tplink-easysmart](https://github.com/lucavb/terraform-provider-tplink-easysmart).
Each host is registered in `hosts/switch/enum.nix` under
`flake.switchConfigurations.<name>` and compiled to `config.tf.json` by
`flake/network/switch-s1.nix`.

Unlike the NixOS-style hosts above, these aren't `mkCfg`-generated systems —
there's nothing to activate on the switch itself, so `terraform`/`tofu` runs
from the workstation against the switch's web UI.

```bash
nix run .#switch-S1              # plan (default, read-only)
nix run .#switch-S1 -- apply
```

The admin password is decrypted at run time from
`secrets/secrets/network/S1.age` (declared in that repo's
`secrets/manifest.nix`, same convention as every other secret consumed via
`common/home/age.nix`) using the `~/.ssh/agenix/id_mlkem` (fallback `id_ed25519`) identity with `age`,
and exported as `TF_VAR_switch_s1_password` — it is never stored in this repo.
State lives outside the repo, in
`$XDG_STATE_HOME/infra-nixCfg/tofu/switch-S1`.

To create the secret itself (from inside `secrets`, after entering
its devshell so `ragenix`/`RULES` are set up):

```bash
ragenix -e secrets/network/S1.age
```

## Host Directory Layout

Files are auto-imported via `lib.custom.scanPaths`. The host's primary
module is `<hostName>.nix`; supplementary files vary by platform.

Typical NixOS host:

```
hostname/
├── hostname.nix                # primary config
├── hardware.nix                # nixos-generate-config output
├── topology.nix                # network topology position
├── disko.nix                   # disk layout
├── home/                       # host-specific home-manager
├── programs/
└── services/
```

Darwin host:

```
hostname/
├── hostname.nix                # primary config
├── fstab.nix                   # mountpoints
├── defaults/                   # macOS `defaults` overrides
├── programs/
└── services/
```

## Adding Host

1. Create `hosts/{platform}/{hostname}/`
2. Add `<hostName>.nix` (and any platform-specific files)
3. Register in `hosts/{platform}/enum.nix` using `mkCfg`

## Rebuild

```bash
hts  # System rebuild
```

`hts`, `hms` and `bootstrap` pick the flake attribute from `hostname`.

### L1N: one-time switch from the old `T2` name

The NixOS install on L1 (the T2-chip MacBook) was created as host `T2`.
That configuration is now `L1N` (`nixosConfigurations.L1N`,
`homeConfigurations.L1N`, installer `l1n-iso`). `T2` now belongs to an HP t640
k3s worker. Until L1's NixOS is switched once, its hostname is still `T2`, so a
plain `hts` would select the t640's config, with its disks, bootloader and k3s
role. `utils/common.sh` (`refuse_stale_l1n_hostname`) stops `hts`, `hms` and
`bootstrap` when the hostname is `T2` on Apple hardware.

Boot L1 into NixOS and run this from the repo root (this branch or master):

```bash
git pull
sudo nixos-rebuild build --flake .#L1N     # optional dry run; nothing is activated
sudo nixos-rebuild switch --flake .#L1N    # sets networking.hostName = "L1N"
hostname                                   # must print L1N
hms                                        # now selects homeConfigurations.L1N
```

If `hostname` still shows `T2` after the switch, reboot. After that, `hts` and
`hms` work as usual.

Secrets and keys:

- The hostname comes from `hostSpec.hostName` (`common/hosts/all/misc.nix`).
  `secrets` has no entries keyed by `T2` or `L1N`. Its
  `homelab.disks` and `homelab.facter` cover only T1, T3 and MON1, so the
  rename changes no secret lookups for this machine.
- Home Manager agenix decrypts with the user key
  `~/.ssh/agenix/id_ed25519`, not a host key. That key must already be on L1's
  NixOS. Only VPS and k3s hosts use the system identity
  `/var/lib/agenix/id_ed25519`, and L1N is neither.
- `hosts/nixos/L1N/{disko,hardware}.nix` were moved unchanged from the old
  `T2`, so filesystems and the systemd-boot setup stay the same.
- `T2.lan` and SSH `known_hosts` entries for `T2` now mean the t640. Remove any
  stale MacBook entry on other machines (`ssh-keygen -R T2.lan`).

## Remote NixOS Bootstrap

Use `nixos-anywhere` for first install/reinstall of any NixOS host declared in
`.#nixosConfigurations`. The devshell provides a thin safety wrapper named
`bootstrap-remote` that keeps host details explicit instead of baking provider
endpoints into the script.

Enter the devshell first:

```bash
nix develop
```

Run non-destructive checks against a rescue/current Linux SSH target:

```bash
bootstrap-remote <host> --target root@203.0.113.10 --check
```

Targets may be root or a regular user. Regular-user targets, such as Ubuntu's
`ubuntu` cloud user, must have passwordless sudo because disk inspection and the
final install need root privileges:

```bash
bootstrap-remote <host> --target ubuntu@203.0.113.10 --check
```

Then run the destructive install only after confirming the SSH target and checked
disk are correct:

```bash
bootstrap-remote <host> --target root@203.0.113.10 --yes-destroy-disk
```

By default the wrapper checks `/dev/sda` before install. Override that when a
host's disko layout targets a different device:

```bash
bootstrap-remote <host> --target root@203.0.113.10 --disk /dev/vda --check
```

The wrapper evaluates `.#nixosConfigurations.<host>` locally, checks SSH access,
checks the target disk, then calls `nixos-anywhere --flake .#<host> --build-on
remote`. Remote building is the default because this workstation may be macOS
while the target is Linux.

If an agenix identity is needed on the installed system, the wrapper copies a
local private key into the new root as `/var/lib/agenix/id_ed25519` via
`nixos-anywhere --extra-files`. By default it uses
`${HOME}/.ssh/agenix/id_ed25519` or `AGENIX_IDENTITY_PATH`; pass
`--agenix-identity <path>` to be explicit, or `--no-agenix` for hosts that do not
need system-level agenix at bootstrap. Never commit this private key.

Useful options:

```bash
bootstrap-remote <host> --target root@203.0.113.10 --port 2222 --check
bootstrap-remote <host> --target root@203.0.113.10 --ssh-identity ~/.ssh/rescue --check
bootstrap-remote <host> --target root@203.0.113.10 --build-on auto --check
```

### VPS Examples

`VPS0`, `VPS1`, and `VPS2` are first-class NixOS hosts in this flake:

- `VPS0` is the Oracle Cloud VM.Standard.A1.Flex VPS in Mumbai. It is
  `aarch64-linux`, boots via UEFI GRUB installed as removable media, uses OCI
  DHCPv4 matched by its NIC's MAC, and its disko layout targets the stable OCI
  by-id path of its boot volume. Both values live in the private
  `secrets` (`homelab.macs.VPS0`, `homelab.disks.VPS0`).
- `VPS1` is the Mumbai KVM VPS. It uses static private IPv4
  `10.10.10.51/24` and is reached for deploys through public NAT
  (`network.vps.VPS1` in secrets).
- `VPS2` is the Germany KVM VPS. It is IPv6-only (`/64` from `network.vps.VPS2`) with gateway `fe80::1` on `eth0`.

`VPS1` and `VPS2` disko layouts target `/dev/sda`; `VPS0` targets its OCI by-id
disk. For an Oracle Ubuntu image, bootstrap through the `ubuntu` user only after
confirming passwordless sudo works.

```bash
# VPS0's by-id disk path: homelab.disks.VPS0 in secrets
# Addresses/ports: network.vps.<host> in secrets
bootstrap-remote VPS0 --target ubuntu@<VPS0-address> --disk /dev/disk/by-id/scsi-<VPS0-volume-id> --check
bootstrap-remote VPS0 --target ubuntu@<VPS0-address> --disk /dev/disk/by-id/scsi-<VPS0-volume-id> --yes-destroy-disk

bootstrap-remote VPS1 --target root@<VPS1-address> --port <VPS1-sshPort> --check
bootstrap-remote VPS1 --target root@<VPS1-address> --port <VPS1-sshPort> --yes-destroy-disk

bootstrap-remote VPS2 --target root@<VPS2-address> --check
bootstrap-remote VPS2 --target root@<VPS2-address> --yes-destroy-disk
```

### Home lab: roles and bring-up order

| Host | Hardware                         | Role                                                 | LAN address                     |
| ---- | -------------------------------- | ---------------------------------------------------- | ------------------------------- |
| T1   | HP t640, lowest spec + USB 3 NIC | Edge router: ImmortalWrt VM (DMZ; PPPoE optional)    | host `192.168.2.3`, router `.1` |
| T2   | HP t640, highest spec            | Sway GUI + API-backed AI agents + k3s worker         | DHCP, `T2.lan`                  |
| T3   | HP t640, medium spec             | k3s server + RSSHub `:31200`, SSH portfolio `:30022` | DHCP, `T3.lan`                  |
| MON1 | Lenovo S100 (Atom, 2 GiB)        | Status page `:80`, Grafana `:3000`, blackbox probes  | DHCP, `MON1.lan`                |

Household services live on T1. Lab applications live on T3 and can use T2 as a
k3s worker. MON1 monitors the hosts independently. Keep home automation under
T1's systemd so it can start and recover independently of the k3s control plane.

#### Home Assistant on T1

`T1/home-assistant.nix` declares the digest-pinned Home Assistant `2026.11.2`
container (compatible with E1's Companion app `2026.11.1`), Mosquitto, MQTT
topic permissions, and persistent storage. The stack is enabled once the
pinned private flake input contains both `secrets/homelab/mqtt-home-assistant.age`
and `secrets/homelab/mqtt-wled-desk.age`. MON1 probes `http://192.168.2.3:8123`
through blackbox. Keep TCP 8123 and 1883 off WAN port forwards.

1. Open `http://192.168.2.3:8123` on the trusted LAN and create the owner account.
2. Add the MQTT integration using broker `192.168.2.3:1883` and username
   `home-assistant`. Enter the decrypted client password at onboarding.
3. Connect the WLED ESP32 to T1's dedicated `R1` 2.4 GHz AP (`192.168.50.0/24`)
   and add WLED in Home Assistant using its leased IP. The container uses a
   bridged network and multicast does not cross the routed subnet, so use manual
   setup for the native WLED integration and MQTT for discovery, sensor
   telemetry, and optional MQTT light control. In WLED MQTT settings, use the
   same broker (`192.168.2.3:1883`) with username `wled-desk` and device topic
   `wled/desk`. Leave the firmware's discovery prefix as `homeassistant`.
   Check that temperature and humidity update after the ESP32 restarts.
4. Keep Home Assistant backups off T1. Nix owns the base YAML. Onboarding,
   integration credentials, UI automations, and history persist under
   `/var/lib/home-assistant`. MQTT persistence is under `/var/lib/mosquitto`.

On T1, check the services with
`systemctl status podman-home-assistant mosquitto`. For Kubernetes practice,
use the lab workloads on T3. Start with
`sudo k3s kubectl -n rsshub get deployments,pods,services,pvc -o wide` and
`sudo k3s kubectl -n rsshub logs deployment/rsshub --tail=30`, then trace
those objects back to [the Nix manifest](nixos/T3/rsshub.nix).

All four share `hosts/nixos/_homelab/base.nix` (key-only SSH, node-exporter
for MON1 to scrape); the t640s also share `_homelab/t640.nix` (systemd-boot,
disko layout), and T2/T3 add `_homelab/agents.nix` (user lingering,
inotify/nofile limits, zram, systemd-oomd) so many API-backed agents can run
there instead of on L1; SSH in and start them in tmux/herdr. Every box installs the same way, using T1's steps below: PXE
into `t1-netboot` (it's a generic image, so any of them can boot it), run
`utils/collect_hw.sh`, then `bootstrap-remote <host>`. After that,
`deploy .#<host>`.

Host identifiers that shouldn't be public (the facter report with its
component serials, NIC MACs, disk by-id paths) go in the **private**
`secrets` under `homelab` (`flake/homelab.nix` there, with
reports at `homelab/facter/<host>.json`), and this repo reads them from
`inputs.secrets.homelab`. Hosts without a report fall back to
`_homelab/facter-placeholder.json` (`{}`, facter off).

Bring them up in this order, because each step needs the one before it:

1. **T1** — until the router is up, nothing else gets a `.lan` name or
   internet. On R0, set the DMZ host to `192.168.1.254`, then run
   `nix run .#r1-router root@192.168.2.1` from a machine wired to S1. That
   needs `secrets/network/R1.age` (the generated root password) in
   `secrets`; see "WAN modes" for later switching to PPPoE.
2. **MON1** — so you can watch the rest come up. The Grafana admin password is
   generated on first start: `ssh root@MON1.lan cat /var/lib/grafana-secrets/admin-password`.
   The status page is `http://mon1.lab.qezta.com` (LAN and tailnet; `/status.txt`
   for terminals, `/status.json` for programs), and the built-in panel shows it
   on tty1. Log in there with Alt+F2; Alt+F1 goes back. For ntfy alerts and the dead
   man's switch, put a topic's full URL (`https://ntfy.sh/<long random name>`) in
   `secrets/homelab/MON1-ntfy.age` in secrets, encrypted for MON1.
3. **T3**, then **T2** — the k3s server must be available before its worker
   joins. See [the k3s runbook](../docs/homelab-k3s.md) for token provisioning,
   workload placement, storage, and backup requirements. T1 stays outside
   Kubernetes so cluster workloads cannot disrupt routing.

S1 ports 1–4 carry T3, T1 (router), MON1 and T2; port 5 uplinks the
unmanaged switch S2, which carries the workstations (L1, M1). The port map was
measured from S1's per-port counters on 2026-11-19, so re-measure after
recabling. Neither switch is fully monitorable: S1 (Easy Smart) has no SNMP,
so MON1 only pings it and probes its web UI, and S2 can't be monitored at all.

### M1 (phone) on Ethernet

M1 joins the LAN through its USB-C Ethernet adapter (Realtek, built into the
kernel). The router reserves `192.168.2.7` for the adapter's MAC
(`homelab.macs.M1-eth`), so `deploy .#M1` works as soon as it's plugged in.
That depends on a few things outside this flake:

- sshd starts at boot from `~/.termux/boot/sshd` (`common/hosts/droid/ssh.nix`),
  which needs the `com.termux.launcher.nix.boot` add-on installed and opened
  once.
- Android must not stop the app in the background: keep it on the battery
  allowlist (`adb shell dumpsys deviceidle whitelist +com.termux.launcher.nix`).
- Turn off "Mobile data always active" so Ethernet carries the traffic:
  `adb shell settings put global mobile_data_always_on 0`. Android already
  prefers Ethernet once it passes the internet check through R1.

Without Ethernet, use the USB route: `adb forward tcp:18022 tcp:8022`, then
`deploy .#M1-adb` (or `ssh M1-adb` if you have a matching SSH alias). If your
workstation cannot build `aarch64-linux`, copy the inputs over and build on
the phone. The copy command below assumes that SSH alias is configured:

```sh
HOME_ON_PHONE=/data/data/com.termux.launcher.nix/files/home
meta=$(nix flake archive --json --dry-run .)
nix copy --no-check-sigs --to "ssh-ng://M1-adb?remote-program=$HOME_ON_PHONE/.nix-profile/bin/nix-daemon" \
  "$(jq -r .path <<<"$meta")" "$(jq -r '.inputs["secrets"].path' <<<"$meta")"
# on the phone:
nix build --impure "path:<archived source>#nixOnDroidConfigurations.M1.activationPackage" && ./result/activate
```

`--impure` is required: nix-on-droid's own modules call `builtins.storePath`,
which `nix-on-droid switch` also builds around with `--impure`. Only the flake
source and `secrets` are copied: every other input is public and
the phone downloads it compressed, which is far faster than `nix flake archive
--to` pushing all of them uncompressed over adb.

For a nix-android controller while Ethernet occupies the USB-C port, the
`adb-tcp-on` shortcut enables a persistent ADB listener. Use it only on a
trusted LAN with authorized ADB keys, and run `adb-tcp-off` when finished.

### T1 (HP t640 thin client) — PXE/facter bootstrap

`T1` is a diskless-by-default thin client bootstrapped over PXE. Unlike the VPS
hosts, it has no known-good `hardware-configuration.nix`: hardware detection
comes from [nixos-facter](https://github.com/nix-community/nixos-facter)
(`hardware.facter.reportPath` in `hosts/nixos/_homelab/base.nix`, module
upstreamed into nixpkgs). Until a host's report is in
`secrets` (`homelab.facter.<host>`), it gets a `{}` placeholder
and `hardware.facter.enable` stays off, so evaluation is safe before you've
touched the hardware.

`t1-netboot` (`.#nixosConfigurations.t1-netboot`) is a minimal PXE ramdisk
image — no desktop stack, just enough to run `nixos-facter` and act as the
`nixos-anywhere` install source. It is not a deploy-rs target; it is only ever
booted over the network.

1. Serve `t1-netboot` over PXE. It's the same image for every home-lab box,
   with sshd and your key already in it, so the target needs no console.

   **From a Mac** (no Linux box on the LAN yet). CI builds the bundle, since
   a Mac can't build x86_64-linux. Get the newest one:

   ```bash
   gh run download -R DivitMittal/infra-nixCfg -n t1-netboot-bundle -D ~/t1-netboot \
     "$(gh run list -R DivitMittal/infra-nixCfg -w netboot-build.yml -s success -L 1 --json databaseId -q '.[0].databaseId')"
   ```

   _Direct cable (recommended):_ the Mac's USB-C Ethernet adapter goes
   straight to the target's **onboard** port, and the target's USB adapter
   goes to a GN XPON LAN port for internet (the installer downloads packages).
   Find the adapter's interface name with `networksetup -listallhardwareports`.

   ```bash
   sudo nix run .#pxe-serve-darwin -- ~/t1-netboot --direct en7   # your adapter's name
   ```

   The Mac takes `10.42.0.1` on that cable and hands the target a
   `10.42.0.1xx` lease with **no gateway or DNS**, so the target's internet
   stays on its USB adapter. The dnsmasq log shows the lease
   (`DHCPACK(en7) 10.42.0.1xx ...`); SSH to that address.

   _Shared LAN:_ with the Mac and target on the same network (for example the
   Mac on the GN XPON's Wi-Fi and the target on a GN XPON LAN port), run it
   without `--direct`. dnsmasq is then **proxy-DHCP**: the GN XPON keeps
   handing out addresses and dnsmasq only answers PXE. This fails if the GN
   XPON doesn't pass broadcasts between Wi-Fi and LAN.

   Either way, TFTP carries only the small iPXE binary, and darkhttpd on
   `:8080` serves the kernel and initrd. If macOS asks whether to accept
   incoming connections, allow them. Ctrl-C once the target has booted.

   **From a Linux box** on the target's network: `sudo nix run .#pxe-serve`
   (pixiecore, builds everything locally).

2. PXE-boot the T640 into that image, then collect its hardware report,
   disks and NICs from the workstation (read-only):

   ```bash
   ssh root@<target-ip> 'bash -s' < utils/collect_hw.sh > <host>-hw.txt
   ssh root@<target-ip> cat /tmp/facter.json > <host>-facter.json
   ```

   Add the report to **`secrets`** as
   `homelab/facter/<host>.json`, register it under `homelab.facter` in that
   repo's `flake/homelab.nix` (with the host's NIC MACs and disk by-id
   path), then `nix flake update secrets` here. Don't commit it
   to this public repo.

3. Confirm the target disk (`lsblk` from the PXE shell — `hosts/nixos/_homelab/t640.nix`
   assumes `/dev/sda`, adjust if the report says otherwise), then install for
   real from the still-PXE-booted host:

   ```bash
   bootstrap-remote T1 --target root@<pxe-booted-ip> --disk /dev/sda --check
   bootstrap-remote T1 --target root@<pxe-booted-ip> --disk /dev/sda --yes-destroy-disk
   ```

4. Once installed to local disk, T1 behaves like any other NixOS host —
   rebuild via `hts` locally, or wire it into `hosts/deploy.nix` for deploy-rs
   if you want remote deploys later.

### T1 as an edge router: multi-PPPoE OpenWrt/ImmortalWrt VM

Besides being a plain NixOS host, T1 also hosts a multi-PPPoE OpenWrt/
ImmortalWrt router as a VM, using T1's two (or more) physical NICs via
macvtap passthrough — one toward the ISP, one toward the home LAN. The
router VM itself terminates two PPPoE lines on the WAN side (each behind its
own `kmod-macvlan` MAC-VLAN device) and load-balances them with `mwan3`.

Why a hand-rolled `qemu-kvm` service instead of `microvm.nix` or Proxmox:
`microvm.nix` only boots **NixOS** guests (it turns `nixosConfigurations`
into disk images — no path for a foreign OS image), and Proxmox doesn't
offer a categorically different hypervisor tier (same KVM stack under Debian
plus a UI). Running `qemu-system-x86_64 -enable-kvm` directly gets the same
KVM acceleration with no framework mismatch. See
`hosts/nixos/T1/router-vm.nix` for the full systemd-networkd (macvtap
netdevs) + systemd service definition.

The router VM's config is split the same way as everything else in this
repo:

- **Imagebuilder** (`flake/network/openwrt/openwrt-images.nix`) builds a minimal bootable
  base image — `openwrt-r1-router` / `immortalwrt-r1-router` — with the
  multi-PPPoE-related packages (`kmod-macvlan`, `mwan3`, `luci-app-mwan3`,
  `kmod-pppoe`, `ppp-mod-pppoe`, ...) baked in, so a fresh boot is
  immediately capable offline. It does not configure any UCI itself.
- **nuci** (`hosts/openwrt/R1/`, deployed via `flake/network/openwrt/openwrt-r1.nix`)
  owns all ongoing declarative config — the multi-PPPoE WAN interfaces,
  `mwan3` balanced policy, and moving the LAN to `192.168.2.1` —
  pushed post-boot (`nix run .#r1-router <target>`). This replaced an
  earlier one-shot `uci-defaults` script that
  used to be baked into the image at build time.

The VM attaches the LAN NIC first, so the guest sees `eth0` = LAN and `eth1` =
WAN, which matches a stock x86 image. The image bakes in one setting, the LAN
address `192.168.2.1` (a `uci-defaults` file in `flake/network/openwrt/openwrt-images.nix`).
A stock `192.168.1.1` LAN would overlap R0's `192.168.1.0/24` on the WAN side
in DMZ mode, so even a fresh guest answers at `192.168.2.1`. The T1 host keeps its own LAN address,
`192.168.2.3`, on a `lan-host` macvlan, so you can still SSH in while the
router guest is down.

**This is unverified on real hardware** — T1 isn't physically bootstrapped in
this branch, and the two physical NIC names in `router-vm.nix`
(`wanPhysIface` / `lanPhysIface`) are placeholders. Confirm the real names
via `ip link` and adjust before relying on this.

#### Building both images

```bash
nix build .#openwrt-r1-router
nix build .#immortalwrt-r1-router
```

Both are `x86_64-linux`-only outputs (the upstream ImageBuilders only support
an `x86_64-linux` builder host — build these from a Linux machine or a
Linux remote builder, not from macOS directly). `router-vm.nix` defaults to
booting `immortalwrt-r1-router`; switch to `openwrt-r1-router` by
changing the one `routerImagePackage` line.

#### VM service lifecycle

```bash
systemctl status openwrt-router-vm
systemctl restart openwrt-router-vm   # e.g. after switching the image package
journalctl -u openwrt-router-vm -f    # serial console output (qemu -serial mon:stdio)
```

`ExecStartPre` idempotently decompresses the current image package's
`.img.gz` into `/var/lib/openwrt-router/disk.img`, re-extracting only when
the source store path changes (tracked via a stamp file) — so restarting the
service doesn't re-run a fresh install every time. `Restart=always` keeps the
router VM up across crashes/kernel panics inside the guest.

#### Entering real PPPoE credentials

The declarative UCI config (`hosts/openwrt/R1/modules/network.nix`)
intentionally does **not** bake real PPPoE credentials into the Nix store or
this repo, matching this project's existing no-secrets-in-store convention
— it only ever contains clearly-commented `CHANGEME` placeholders.

Real per-line credentials are injected the same way R1's root password is:
two agenix-encrypted secrets in `secrets`
(`secrets/network/R1-wan1.age`, `secrets/network/R1-wan2.age`, each
containing `username\npassword`), decrypted at deploy time and written over
SSH to `/etc/nuci/wan{1,2}-credentials` by `flake/network/openwrt/openwrt-r1.nix`'s
`set_wan_credentials` step. A `nuci` reconcile.d hook
(`hosts/openwrt/R1/modules/wan-credentials.nix`) then applies them to live
UCI on every `nix run .#r1-router <target>` deploy — no manual LuCI/`uci
set` step needed once those two secrets exist. Create them first (from
inside `secrets`, in its devshell):

```bash
ragenix -e secrets/network/R1-wan1.age
ragenix -e secrets/network/R1-wan2.age
```

If you'd rather enter credentials manually instead (e.g. before the secrets
exist), the same fields are reachable via LuCI (`Network > Interfaces >
wan1`/`wan2` > Edit) or:

```sh
uci set network.wan1.username='...'
uci set network.wan1.password='...'
uci set network.wan2.username='...'
uci set network.wan2.password='...'
uci commit network && /etc/init.d/network reload
```

— but the reconcile.d hook will overwrite these on the next deploy once the
secrets exist, since nuci reconciles the whole declared config on every run.

#### Switching mwan3 from balanced to failover

The default `mwan3` policy (`balanced`) weights both PPPoE lines equally
(`metric='1'`, `weight='3'` on both members). To switch to primary/backup
failover instead, give the backup line a higher metric than the primary
(mwan3 prefers lower metrics) — e.g. from the LuCI mwan3 app, or:

```sh
uci set mwan3.wan2_m1_w3.metric='2'   # wan1 stays primary at metric 1
uci commit mwan3
mwan3 restart
```

#### Phone tethering as extra WANs

A phone can join the router as an additional uplink in two ways, usable
separately or both at once. Both are declared in every WAN mode and sit in
mwan3 next to the primary WAN(s), so nothing needs redeploying to use them:

| Way                | Plug in                                        | Guest interface      |
| ------------------ | ---------------------------------------------- | -------------------- |
| Ethernet tethering | phone's USB-C Ethernet adapter, any S1/S2 port | `phone_eth` (`eth2`) |
| USB tethering      | phone straight into T1's front USB 3.0 port    | `phone_usb` (`usb0`) |

- **Ethernet:** the phone runs its own DHCP server on the flat LAN wire. The
  guest has a third NIC (`phone-mvtap`, MAC `02:00:00:00:01:01`) on `lan0`
  that only DHCPs from the phone. The router's dnsmasq ignores that MAC, but
  other LAN devices may still get an answer from the phone's DHCP server
  while tethering is on, so prefer the USB way for long sessions.
- **USB:** T1 passes the phone through to the guest with qemu `usb-host`,
  matched by common phone vendor IDs. Pin it to the front port instead by
  setting `frontUsbPort` in `hosts/nixos/T1/router-vm.nix` (read bus/port from
  `lsusb -t` with the phone plugged in).

Policy: `balanced` by default. Each uplink that passes its `track_ip` probes
(1.1.1.1, 8.8.8.8, 9.9.9.9) carries connections in proportion to its weight
(primary 3, phones 2). Balancing is per connection, so parallel downloads get
faster, a single stream does not. When R0 or the line goes down, its probes
fail and everything moves to the phone(s) within about 15 s. To keep the
phones idle until the primary fails, use the `failover` policy:

```sh
uci set mwan3.default_rule.use_policy='failover'
uci commit mwan3 && mwan3 restart
```

(or change `default_rule` in `network.nix` to make it permanent).
Check with `mwan3 status`. Requires the T1 host rebuild (new NIC and USB
passthrough, restarts the VM) and a router deploy.

#### WAN modes: DMZ (default) and PPPoE

`hosts/openwrt/R1` takes a `wanMode`:

| Mode    | R0 setup                              | WAN on the R1 guest                              | Deploy                               |
| ------- | ------------------------------------- | ------------------------------------------------ | ------------------------------------ |
| `dmz`   | Router mode, DMZ host `192.168.1.254` | static `192.168.1.254/24`, gateway `192.168.1.1` | `nix run .#r1-router <target>`       |
| `pppoe` | Bridge mode                           | two PPPoE lines balanced by mwan3                | `nix run .#r1-router-pppoe <target>` |

DMZ mode needs only `secrets/network/R1.age`. In this mode, R0 still
NATs, so the home LAN sits behind double NAT (fine for normal use; port
forwards must be opened on the R1 only, since R0's DMZ forwards everything).
PPPoE mode also needs the two `R1-wan{1,2}.age` credentials above. Deploying
one mode over the other converts the router declaratively.

R0 is the Excitel ONT on the unlocked vendor firmware (see "R0 (ONT)"
below). It dials PPPoE itself and also relays PPPoE (`BridgeInterface`), so
both `dmz` and `pppoe` work against it. Excitel allows one session per
account, so R1 dialing the same account through the relay kicks R0 off.

#### Cloudflare WARP (ad hoc, off by default)

`hosts/openwrt/R1/modules/warp.nix` declares a WireGuard interface
`warp` from a free WARP account made with `wgcf` (no Cloudflare Zero Trust).
The profile lives in `secrets/network/R1-warp-profile.age` and is pushed
on every `nix run .#r1-router <target>` deploy. The interface is
configured but left down, so normal routing is unchanged.

```sh
ssh root@192.168.2.1 ifup warp     # all internet traffic via WARP
ssh root@192.168.2.1 ifdown warp   # back to the normal WAN
```

### R0 (ONT)

R0 is an EcoNet T2122A ONT on Excitel EPON. It boots
the unlocked vendor image from its slave bank; stock Excitel
`T2122-V1.32EXU` is on main. Settings are declared in `hosts/vendor/R0`:

```sh
nix run .#r0-vendor              # diff
nix run .#r0-vendor -- apply     # converge tcapi values, restart the hook
nix run .#r0-vendor -- hook      # REQUIRED after every R0 reboot
nix run .#r0-vendor -- hook-status
```

Excitel only accepts PPPoE from stock's base + 2 MAC (kept in
`R0-vendor.age`, `_wan`). The
unlocked build picks another, so without the hook R0 has fiber but no
internet (`CHAP authentication failed`). Banks, backups, recovery, and the
full story are in [hosts/openwrt/R0/PROCESS.md](openwrt/R0/PROCESS.md).

#### OpenWrt config (future, not deployed)

`hosts/openwrt/R0` was built for the first unit, a GX/Titanium T2122A
(EcoNet EN7528, 2x GbE, MT7603 + MT7663 Wi-Fi), now retired. It targets the
OpenWrt port from
[unlocked-GX-Titatnium-2122A](https://github.com/itsundef/unlocked-GX-Titatnium-2122A/blob/main/docs/OPENWRT-PORT.md)
on the slave bank, with a vendor image on the main bank as the fallback.
What is actually flashed, where the pre-change dump is, and the steps from
the current boot to this config are in
[hosts/openwrt/R0/PROCESS.md](openwrt/R0/PROCESS.md).

GPON/PON on OpenWrt was abandoned (the `econet-xpon` driver never brings the
fiber up), so `hosts/openwrt/R0` is now a LAN-only dumb AP + switch with no
WAN. It is kept for future use and is not deployed. OpenWrt is still on the
Titanium's slave bank; the current R0 has no OpenWrt.

| Port / radio    | Bridge   | Goes to                                |
| --------------- | -------- | -------------------------------------- |
| `lan1`          | `br-lan` | cabled to T1; home LAN                 |
| `lan2`          | `br-lan` | S2, home LAN; management `192.168.2.9` |
| 2.4 GHz + 5 GHz | `br-lan` | home LAN Wi-Fi, leases from R1         |

R1 is the only router and R0's gateway/DNS (`192.168.2.1`). R0 runs no
firewall, DHCP, DNS or RA: it is a dumb AP, everything bridges into a single
`br-lan`. Its radios replace the old ISP Wi-Fi: one SSID, every client on
`192.168.2.0/24`. T1's RTL8821CU adapter is left for the dedicated IoT/WLED
AP on 2.4 GHz channel 1 (if R0 is later flashed, pick a non-overlapping
2.4 GHz channel in `hosts/openwrt/R0/modules/wifi.nix`).
`br-lan` also keeps the kit's `192.168.1.99`, so a laptop with a static
192.168.1.x on `lan2` can always reach R0.

Secrets, all in `secrets/secrets/network/`, pushed over SSH by
`nix run .#r0-ont` and applied by hooks on R0. The UCI JSON stays
secret-free:

- `R0.age`: root password (the kit ships an empty one).
- `R0-wifi-psk.age`: the Wi-Fi passphrase. Keep the old one so existing
  clients reconnect by themselves.

(There is no `R0-gpon.age` any more; R0 does no GPON.)

The deploy below is only relevant if the config is ever put on the device.
The live flash state, and the rule against rewriting the bank the ONT is
executing, are in
[hosts/openwrt/R0/PROCESS.md](openwrt/R0/PROCESS.md).

Deploy (LAN-only dumb AP, config-only for now):

1. Create the two secrets and run `nix flake update secrets`.
2. Check the plan with `nix run .#r0-ont root@192.168.1.99 --diff` from a
   machine on R0's `lan2` with a 192.168.1.x address.
3. Deploy R0: `nix run .#r0-ont root@192.168.1.99`. Its LAN moves to
   `192.168.2.9`; `lan1` + `lan2` + both radios bridge into `br-lan`.
4. Cable `lan1` and `lan2` into the home LAN switches.
5. Check: `ssh root@192.168.2.9 'brctl show; iw dev'`.

### T1 Tailscale (subnet router)

T1 runs tailscaled on the NixOS host and advertises `192.168.2.0/24`, with
subnet SNAT enabled, local DNS preserved and no exit node. The daemon stays
outside the router VM, and both networkd and NetworkManager leave its
interface unmanaged. Its optional enrollment key is
`secrets/homelab/T1-tailscale.age` in the private secrets input.

The personal tailnet policy, router tag, route auto-approval and CI identity
are declared through Terranix/OpenTofu. Follow [the tailnet setup guide](../docs/tailscale.md)
for existing-policy adoption, encrypted state, enrollment and verification.
Linux remote clients must enable subnet-route acceptance. CI is granted only
TCP access to the T3 cache, not LAN management access.

### T1 dedicated access point (R1)

`hosts/nixos/T1/r1-ap.nix` runs T1's RTL8821CU USB adapter as a 2.4 GHz,
20 MHz WPA2-PSK/CCMP AP with SSID `R1` on channel 1 (`countryCode = "IN"`,
Wi-Fi 5/VHT and 802.11h disabled, and Bluetooth disabled on T1 to avoid
2.4 GHz coexistence overhead on the single-radio combo dongle).
The interface is named `r1ap0` by driver (`rtw88_8821cu`) rather than USB port.
Its passphrase stays in `secrets/secrets/homelab/t1-wled-ap.age`
and is decrypted by agenix to `/run/agenix/r1-ap` (readable by root when
onboarding clients such as the ESP32 WLED controller).

The AP gateway is `192.168.50.1/24`, with DHCP leases `.20` through `.99` and
DNS pointed at R1 (`192.168.2.1`). `hosts/openwrt/R1/modules/r1-ap.nix` adds a
static route (`r1_ap`) on R1 for `192.168.50.0/24` via T1 (`192.168.2.3`),
allowing LAN clients and Home Assistant to reach AP clients (such as WLED's
HTTP/JSON API and MQTT) without double NAT. Use the leased IP for Home
Assistant; multicast discovery does not automatically cross the routed subnet.
Wi-Fi carries control and MQTT traffic; HyperHDR continues to use USB Adalight.

Verify `systemctl status hostapd dnsmasq`, `iw dev r1ap0 info`, the DHCP lease
in `/var/lib/dnsmasq/dnsmasq.leases`, and `ip route show 192.168.50.0/24` on R1
(`192.168.2.1`). An enabled AP and a working route do not prove a client has
associated: check the lease and WLED's `/json/info` endpoint before reporting
client connectivity.

### Firmware/UEFI/BIOS updates (fwupd)

`services.fwupd` is enabled for T1-T3 and L1N (real x86_64 UEFI hardware; see
`common/hosts/nixos/fwupd.nix` for why L2 and ASL1N are excluded). fwupd/LVFS
is the standard cross-vendor tool for this on Linux — Nix can declare the
daemon and its policy, but not a specific firmware version: firmware is
flashed into hardware, not a Nix-store artifact, so applying an update is
still an operator-run step after rebuilding:

```bash
fwupdmgr refresh       # pull latest LVFS metadata
fwupdmgr get-updates   # list what's available for this machine
fwupdmgr update        # apply
```

HP's LVFS coverage for the t640 thin-client line is effectively nonexistent
today (HP's LVFS presence concentrates on EliteBook/EliteDesk/Z-workstation
hardware), so `get-updates` reporting nothing on T1 is expected, not broken.

#### Applying firmware updates over PXE

`t1-netboot` also has `services.fwupd.enable = true;`, so you can check/apply
firmware from the PXE shell — useful before T1 has an installed system, or as
a rescue path afterwards. Important caveats:

- **"Over PXE" only gets you the environment.** The actual flash happens
  locally: fwupd stages a capsule, then on the _next_ reboot the T640's own
  firmware reads and applies it before the OS loads — nothing is written to
  the flash chip mid-session over the network.
- **Requires genuine UEFI-mode PXE boot end-to-end** (UEFI PXE ROM →
  `ipxe.efi` → kernel), not legacy BIOS PXE — otherwise there's no
  `efivarfs`/capsule runtime for fwupd to use. Whether your PXE/TFTP/DHCP
  server boots clients in UEFI mode is configured outside this flake (e.g. in
  `OS-nixCfg-openwrt-router`), not here.
- **No persistent mounts in netboot**, so fwupd can't auto-detect the ESP.
  Mount the target disk's real ESP at `/boot` manually first (matches T1's
  installed-system convention, so no `EspLocation` override is needed once
  it's mounted there):

  ```bash
  lsblk -f                        # find the ESP partition, e.g. /dev/sda1
  mount /dev/sda1 /boot
  fwupdmgr refresh
  fwupdmgr get-updates
  fwupdmgr update                 # stages the capsule; reboot to apply
  ```

### Steady-state deploys

After bootstrap, use deploy-rs rather than `nixos-anywhere`. VPS system deploys
are intentionally system-only; deploy Home Manager separately through the
matching `*-home` node.

```bash
nix eval --raw .#nixosConfigurations.VPS0.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.VPS1.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.VPS2.config.system.build.toplevel.drvPath
deploy .#VPS0 --dry-activate
deploy .#VPS1 --dry-activate
deploy .#VPS2 --dry-activate
deploy .#VPS0
deploy .#VPS1
deploy .#VPS2
```

The VPS deploy nodes intentionally use `magicRollback = false`, so the recovery
plan for broken network/SSH changes is provider console or rescue mode. They
also use `remoteBuild = true` so Linux closures build on the VPSes instead of
the macOS workstation. Prefer local evaluation, dry activation, SSH smoke tests,
and one host at a time for risky VPS changes.

### Home Manager on VPSes

`VPS0`, `VPS1`, and `VPS2` expose standalone Home Manager configurations and
remote deploy-rs nodes. Deploy the NixOS system first so the normal user, SSH
keys, and agenix-backed passwords exist, then deploy the Home Manager profile as
that user.

```bash
nix eval --raw .#homeConfigurations.VPS0.activationPackage.drvPath
nix eval --raw .#homeConfigurations.VPS1.activationPackage.drvPath
nix eval --raw .#homeConfigurations.VPS2.activationPackage.drvPath

deploy .#VPS0-home --dry-activate
deploy .#VPS1-home --dry-activate
deploy .#VPS2-home --dry-activate
deploy .#VPS0-home
deploy .#VPS1-home
deploy .#VPS2-home
```

Inside the devshell, `deploy-home VPS1 --dry-activate` is a shorthand for
`deploy .#VPS1-home --dry-activate`. The local `hms` and `hts` commands still
operate on the current machine's hostname and are not remote deploy wrappers.

### SSH into L1 from the rest of the fleet

`hosts/darwin/L1/services/ssh.nix` enables macOS Remote Login on L1 and
authorizes the same shared pubkey every home-lab box already trusts
(`hosts/nixos/_homelab/base.nix`). Any box that holds the matching private
key — `~/.ssh/agenix/id_ed25519`, present on every `homeConfigurations.*`
host per `common/home/age.nix` — can reach it:

```bash
ssh div@192.168.2.4   # from T2, T3, L2 (NixOS boot), L1N, M1, WSL, colima
```

L2's **Windows** boot slot (`vanee`) needs that same private key copied into
its profile first, since nix-win can't deploy it without committing it to
the store. Run once, from a box that already holds the key:

```bash
utils/provision_l2_ssh_key.sh
```

`hosts/win/L2/main.nix` then declares a `ssh L1` alias via `win.files`, so
`vanee@L2` only needs `ssh L1` once the key exists.

### Desk input sharing (Lan Mouse)

L1 (`192.168.2.4`, wired USB adapter) is the centre of the desk. L2 Windows
(`192.168.2.6`) is above it; T2 (`192.168.2.171`) is to its left. Move back
through L2's bottom edge or T2's right edge to return to L1. The emergency
release shortcut on all three machines is **Ctrl+Shift+Esc**.

`common/shared/lan-mouse.nix` declares the peers, layout, certificate fingerprint
allowlists and Windows task settings for all three machines.
`home/tools/hid/lan-mouse.nix` consumes those settings and manages desktop
startup. Linux builds enable layer-shell capture and
wlroots emulation even though the GTK frontend is disabled. T2 requires a
logged-in Sway session; Lan Mouse starts with `sway-session.target`, not at the
login greeter. L1 starts its LaunchAgent at login. Home Manager installs and
registers `~/Applications/Lan Mouse Desktop.app` and associates the agent with
that app so macOS can identify it for Local Network privacy. L1's nix-darwin
activation uses the packaged `tccutil` to refresh the app's Accessibility
grant after the bundle is installed. Grant Local Network access separately
in System Settings. L1 and L2 use the official v0.11.0 release artifacts.
Update these together: a newer source build can report the same version but
send an event L2 rejects as `invalid event id`, after a successful DTLS
connection. Other hosts do not join this desk automatically.

T2 enables `programs.ydotool` to provide a virtual keyboard when no physical
keyboard is attached. Lan Mouse's wlroots backend needs that keyboard's
keymap to initialize. The ydotool socket remains restricted to its service
group; no desktop user membership is required for this purpose.

The text greeter runs before Lan Mouse, so the Mac's shared keyboard cannot
type into it. With no physical keyboard attached to T2, run
`./utils/t2_console_login.sh` in a terminal on L1. Enter the existing `div`
password at its hidden SSH prompt; the helper types it through T2's virtual
keyboard, then Sway starts the normal Lan Mouse service. The password is not
stored or passed as a process argument. This requires L1's agenix SSH key and
does not enable automatic login or change the password.

L2's Windows boot gets its part through nix-win (`win-deploy L2`), from
`hosts/win/L2/lan-mouse.nix`. That module installs the v0.11.0 Windows release
to `%LOCALAPPDATA%\lan-mouse\bin` and writes
`%LOCALAPPDATA%\lan-mouse\config.toml` from `common/shared/lan-mouse.nix`. Inspect the
settings with `nix eval --json .#lanMouse.windows.L2`.

`hosts/win/L2/desk.nix` turns each `desk.daemons` entry (Lan Mouse and
UniClipboard) into DSC resources: a ComputerManagementDsc `ScheduledTask`
that starts the daemon in vanee's interactive session at login, a
NetworkingDsc `Firewall` rule allowing inbound traffic from the local subnet,
and a `Script` resource that deletes the Block rules Windows records when its
network prompt is dismissed. L2's LAN is classed Public, so without those rules
each daemon would raise that prompt. The task launches the daemon through
`conhost.exe --headless`, so no console window opens; Windows Terminal ignores
`powershell -WindowStyle Hidden`. Each deploy restarts both tasks. The login
task only runs at logon, so a daemon that exhausts its restarts stays down
until the next login or `Start-ScheduledTask 'Lan Mouse'`. Its daemon log is
`%LOCALAPPDATA%\lan-mouse\daemon.log`; L1 logs to `~/.cache/lan-mouse.err.log`.
T2 logs are available through `journalctl --user -u lan-mouse`.

Use `lan-mouse cli list` on each machine to check active peer directions.
Connection logs and a pointer/keyboard handoff establish actual connectivity;
an active peer entry alone does not. On L1, if `lan-mouse.err.log` says
`accessibility permission is required`, the agent can be running with its
peers marked active but cannot capture the pointer. Run the L1 host switch
after installing the Home Manager bundle, or refresh just this grant and
restart the agent:

```bash
sudo /run/current-system/sw/bin/tccutil -s kTCCServiceAccessibility \
  -i org.divitmittal.lan-mouse -e org.divitmittal.lan-mouse
launchctl kickstart -k "gui/$(id -u)/org.nix-community.home.lan-mouse"
```

If the tool cannot update the system TCC database, use System Settings →
Privacy & Security → Accessibility to enable the installed
`~/Applications/Lan Mouse Desktop.app` (use **+** to add it if missing). If
the entry is already enabled but capture is still denied, remove it and add
the installed bundle again, then restart the agent as above.

Check the new log entries for `using capture backend: macos`, then push the
pointer through L1's top edge to test L2. If capture starts but L2 does not
respond, check the app's Local Network permission and L2's daemon log for a
connection attempt at the time of the test.

Certificate replacement requires updating
the public fingerprint in `common/shared/lan-mouse.nix` and reapplying the affected
configurations. Private PEM keys stay on their respective machines.

### Desk clipboard sharing (UniClipboard)

L1, T2, L2's Windows boot and M1 share one UniClipboard (Unic v2) clipboard.
M1 installs the Android app (`app.uniclipboard.android`) through
`hosts/android/M1/device.nix`; `extensions.uniclipboard` sets its switches.
`home/tools/hid/uniclipboard.nix` runs `unicd` as a LaunchAgent on L1 and as
a user service bound to `sway-session.target` on T2, so T2 only syncs while
its Sway session runs. Activation turns telemetry off in the profile's
`config.toml` and, on L1, retires login entries written by `unic service
enable` (or v1's `uniclip service start`), which pin a single store path.
`hosts/win/L2/uniclipboard.nix` ships `unic.exe`/`unicd.exe` through nix-win to
`%LOCALAPPDATA%\uniclipboard\bin` and declares its `desk.daemons` entry, so
it gets the same task and firewall handling as Lan Mouse. Its log is
`%LOCALAPPDATA%\uniclipboard\daemon.log`. Keep other `win.files` for L2 off
the `appdata-local` root (use `home` with an `AppData/Local/...` path):
nix-win silently drops `win.packages` on a root that `win.files` also uses.

Pairings live in each device's profile, not in Nix, and v1 (`uniclip`)
pairings do not carry over. On a new host run `unic init --fresh --name <host>`
once (or `unic migrate` to import v1 history). To pair, run `unic device add`
on a paired device (it prints a 6-digit code and QR), then `unic pair <code>`
on the new one, or "Devices > Pairing code" in the Android app. Compare the
fingerprint on both sides and approve. Check with `unic device list --refresh`
and a round trip with `unic send --to <device> test`.
