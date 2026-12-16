# R0 process

Read this before touching the ONT. `process.nix` holds the same facts as
data (`nix eval .#r0OntProcess --json`). Neither file holds secrets; those
live in `infra-nixCfg-secrets/secrets/network/R0*.age`.

## Which box is R0

R0 is an EcoNet T2122A ONT on Excitel (swapped in around 2026-12-12). It
replaced the first unit, a GX/Titanium T2122A, which now sits unused with
OpenWrt on its slave bank. The two units must not share GPON identity, web
passwords, or flash images. Base MACs, GPON serials and the WAN MACs of
both units are private: they live in `_wan` inside
`infra-nixCfg-secrets/secrets/network/R0-vendor.age`, never in this repo.
The "Previous unit" section at the end covers the Titanium.

## Current state (checked 2026-12-15)

| Bank  | Partition                                        | Header           | Role                            |
| ----- | ------------------------------------------------ | ---------------- | ------------------------------- |
| Main  | `tclinux` (vendor mtd4, flash `0x80000`)         | `T2122-V1.32EXU` | Stock Excitel build, not booted |
| Slave | `tclinux_slave` (vendor mtd7, flash `0x1980000`) | `T2122-V1.33EXU` | Unlocked image, **booted**      |

- Boot flag: `0x31` (slave), one byte at offset `2097152` of `reservearea`.
- The unlocked image reports `/etc/fwver.conf` = `T2122-V1.30`. It is the
  generic retail V1.30 build with a relabelled header, not Excitel's build.
- Both banks read the same `romfile` partition, so settings, accounts and
  PPPoE credentials are shared.
- Fiber: EPON, LLID 0 registered. -18.5 dBm RX is fine.
- WAN: routed PPPoE (`excitel` service, untagged, MTU 1492) plus a PPPoE
  relay (`BridgeInterface = Yes`) for a downstream router.
- Management: Samba root shell and telnet on port 56090, declared in
  `hosts/vendor/R0` and applied with `nix run .#r0-vendor`.
- OpenWrt is **not** on this unit. `hosts/openwrt/R0` is a LAN-only config
  kept for future use.

## PPPoE needs the base + 2 MAC

Excitel's BNG binds the account to the MAC the stock V1.32EXU build dials
from: base MAC + 2 (stock `libwan_svc.so` has an
`incrementMacAddressByTwo` patch). The unlocked V1.30 build gives `nas0_0`
another offset (+1, +3 and +6 were all seen) and the voice PVC `nas3_0`
takes +2. Symptom: fiber up, `pppd` gets `CHAP authentication failed`,
`Wan_PVC0_Entry0.ConnectionError = ERROR_AUTHENTICATION_FAILURE`.

Tried and rejected: base, +1, +3, and the old unit's base + 1. The account
allows one session at a time; a second dial from the +2 MAC evicts the
first.

Fix while the slave bank is booted:

```sh
nix run .#r0-vendor -- hook          # start the watchdog (after EVERY reboot)
nix run .#r0-vendor -- hook-status   # running? MAC, ppp0, log
```

`hosts/vendor/R0/wan-mac-hook.sh` runs from `/tmp` and checks `nas0_0`
every 10 s. On a wrong MAC it moves `nas3_0` to base + 3, sets `nas0_0` to
base + 2 (`_wan.voice_mac` / `_wan.ppp_mac` from `R0-vendor.age`), and
redials `pppd`. `apply` restarts it after each commit. The root
filesystem is read-only squashfs and `/tmp` is RAM, so nothing on this
image survives a reboot. Booting the main bank (flag `0x30`) also fixes
it, since stock does +2 itself.

## Reaching the box

- USB Ethernet `en23` (AX88179B) at `192.168.1.100/24`; R0 is
  `192.168.1.1`. Do not point the Mac's default route at it.
- Samba `\\192.168.1.1\Samba_Share` (share root is `/`). `r0_vendor.py`
  adds a temporary `magic script` line to `/etc/samba/smb.conf` to run root
  scripts, then restores the file. Login comes from `Samba_Entry0` in
  `R0-vendor.age`.
- Telnet `192.168.1.1:56090`, console account from `R0-vendor.age`. Run
  `sh` after login, then `export PATH=/userfs/bin:$PATH` for `tcapi`.
- Serial `/dev/cu.usbserial-5C991001281`, 115200 8N1. Bootloader: press a
  key in the 3 s window.
- Busybox here has no `tr`, `wc`, `tail`, `head -c`, or `pkill`.

### If Samba logins fail

An interrupted `run_root` can leave `/etc/samba/smb.conf` empty (0 bytes),
and every SMB login then fails. Over telnet, run
`tcapi commit Samba_Entry0`. The vendor service rewrites the whole file,
including `[Samba_Share]`. Check that no `magic script` line remains.

## Switching banks

Do this only when asked, with serial attached. Never write the bank that is
executing.

- To main (`0x31` to `0x30`): clearing a bit needs no erase. Vendor shell:
  `mtd writeflash flagsec_main.bin 131072 2097152 reservearea`. Bootloader:
  `memwl 80001000 ffffff30`, `flash dfc0000 80001000 4 0`.
- To slave (`0x30` to `0x31`): `mtd erasesector 2097152 reservearea`, then
  `mtd writeflash flagsec.bin 131072 2097152 reservearea`. Erase nothing
  else in `reservearea`; calibration lives lower in it.
- Writing a bank: `/userfs/bin/mtd -f write FILE SIZE 0 PARTITION` while
  booted from the other bank, then read back the header and a full-length
  hash before touching the flag. Match partitions by label, not mtd index.
  Do not use the web updater: on the old unit it wrote the booted bank.

`flagsec.bin` and `flagsec_main.bin` are in the kit's `firmware/`.

## Backups

All under `~/Downloads/router/R0-backups/` (only copy apart from the
encrypted romfile; keep an off-machine copy):

| Dump               | Unit       | Contents                                                                     |
| ------------------ | ---------- | ---------------------------------------------------------------------------- |
| `20261211-<unit>/` | current R0 | bootloader, romfile, `tclinux`, `tclinux_slave`, `reservearea`, `SHA256SUMS` |
| `20261209/`        | Titanium   | full flash before any change, `SHA256SUMS`                                   |

Encrypted romfile XML in `infra-nixCfg-secrets/secrets/network/`:
`R0-romfile-current.cfg.age` is the current unit (from the 12-11 dump),
`R0-romfile.cfg.age` is the Titanium.

## Kit

`~/Downloads/router/unlocked-t2122a`
(github.com/itsundef/unlocked-GX-Titatnium-2122A) has the images, flag
sectors, and docs (`FIRMWARE.md`, `ACCESS-RECOVERY.md`, `SAMBA-TELNET.md`,
`OPENWRT-PORT.md`). `~/Downloads/router/gx-t2122a-toolkit` is the Python
wrapper.

## Previous unit: GX/Titanium

Kept for the OpenWrt work. As of 2026-12-10: boot flag `0x30`, main ran the
unlocked image, slave held OpenWrt `SNAPSHOT r0-cbe5592` with a provisioned
overlay. OpenWrt never brought the fiber up (`econet-xpon`: `en7570_detect
-2`, `XPON MAC Mode Error`, RX 0), so the config here is LAN-only. Its
pre-change dump (12-09) has `T2122-EPU_1.0` on main and `T2122-V1.32EXU` on
slave. To run OpenWrt on it:

```sh
nix run .#r0-ont root@192.168.1.99 --diff
nix run .#r0-ont root@192.168.1.99   # then 192.168.2.9
```

The first boot answers at `root@192.168.1.1` with an empty password.
Secrets: `R0.age` (root password) and `R0-wifi-psk.age`, neither created
yet.
