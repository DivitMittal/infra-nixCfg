# R0 vendor firmware, declarative

R0 boots the unlocked image (header `T2122-V1.33EXU`, really the generic `T2122-V1.30` build) from its slave bank (flag `0x31`). Stock Excitel `T2122-V1.32EXU` is on main. Its settings
are `tcapi` nodes stored in the `romfile` partition. This directory declares
the ones worth owning. `hosts/openwrt/R0` is a separate LAN-only OpenWrt
config for the slave bank and is not used while the vendor image runs.

| File                                          | Role                                                                                           |
| --------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| `default.nix`                                 | Desired `tcapi` values, `{ Node_Path = { attr = "value"; }; }`. No secrets.                    |
| `r0_vendor.py`                                | Reads live values, prints drift, applies with `tcapi set`/`commit`/`save`, re-reads to verify. |
| `../../../flake/network/vendor/r0-vendor.nix` | `nix run .#r0-vendor` wrapper, Python with pysmb, optional age secrets.                        |

## Use

The Mac needs `en23` at `192.168.1.100/24` and Samba enabled on R0.

```sh
nix run .#r0-vendor              # diff (exit 1 on drift)
nix run .#r0-vendor -- show      # live values of managed keys
nix run .#r0-vendor -- apply     # prompts, then sets, commits, saves, verifies
```

Samba login comes from `_smb` in `R0-vendor.age`, then `R0_SMB_USER` /
`R0_SMB_PASS`, else the kit default `admin`/`1234` (with a warning). `R0_HOST` overrides `192.168.1.1`.

## WAN MAC hook (required on the unlocked image)

Excitel binds the PPPoE account to the MAC the stock `T2122-V1.32EXU` build
dials from, base MAC + 2. The unlocked image is the
generic V1.30 build and gives `nas0_0` a different MAC on every WAN rebuild,
so CHAP fails with `ERROR_AUTHENTICATION_FAILURE` even with the right
password.

`nix run .#r0-vendor -- hook` installs `wan-mac-hook.sh` to `/tmp` and runs
it in the background. Every 10 s it checks `nas0_0`; if the MAC is wrong it
moves the voice PVC (`nas3_0`) to base + 3, sets `nas0_0` to base + 2, and redials
`pppd`. `apply` restarts it automatically after a commit. `hook-status`
shows whether it runs, the WAN MAC, `ppp0`, and the hook log.

The root filesystem is read-only and `/tmp` is RAM, so **rerun `hook` after
every reboot**. Booting the stock main bank (flag `0x30`) instead makes the
hook unnecessary, since that build does +2 itself.

## DHCP reservations

The hook also keeps the reservations for the smart home devices in place.
They live in `_dhcp` in `R0-vendor.age` as `{ "<mac>": "<ip>" }`, with
lower-case MACs. When `udhcpd.conf` does not match, the hook rewrites it,
restarts `udhcpd`, and turns the Wi-Fi off for 20 s so clients ask for an
address again. It gives up after five tries.

Do not use `Dhcpd_Entry*` nodes for this. The firmware loses most of them on
commit. Its vendor-class pools (`Dhcpd_Option60`) also give cameras a dynamic
address even when one is reserved, so the hook disables those pools.

## How it works

Root comes from the Samba `magic script` option. The tool adds that line
to `/etc/samba/smb.conf`, uploads a script to `/tmp`, restores `smb.conf`
right after the upload, and polls the script's log. It removes the log and
the `.sh.out` file Samba leaves, then checks that no `magic script` line
remains. Scripts never reboot.

Two quirks of this firmware are handled in the script. `tcapi` lives in
`/userfs/bin`, which is outside the magic-script PATH. Busybox `printf`
prints nothing.

## Rules

- **Do not search or copy the root filesystem on the live box** (`/lib`,
  `/userfs`). Doing so froze R0 twice on 2026-12-23, and each time it needed a
  power cycle. Unpack the saved image instead: the squashfs starts at the
  `hsqs` magic in `tclinux-T2122-V1.33EXU-unlocked.bin`.
- If Samba logins fail and `smb.conf` is empty, run
  `tcapi commit Samba_Entry0` over telnet. Then check that the hook and `pppd`
  still run, and rerun `hook` if they do not.
- The `romfile` is shared by both banks. An apply here also changes what
  the stock main bank boots with.
- `Samba_Entry0.Active` must stay `Yes`. The tool refuses otherwise, since
  Samba is its only way in.
- Change one area at a time (WAN, Wi-Fi, accounts) and diff before apply.
  Keep serial attached for WAN changes.
- Leave GPON identity, TR-069 credentials, and MACs out of this config.
- Rollback is the romfile dump in
  `~/Downloads/router/R0-backups/20261211-*/flash_backup/mtd1_romfile.bin`
  (also `R0-romfile-current.cfg.age` in the secrets repo).

## Secrets

Optional `secrets/network/R0-vendor.age` in `infra-nixCfg-secrets`. It
decrypts to JSON in the same node shape and is merged over `default.nix`:

```json
{
  "Wan_PVC0_Entry0": { "USERNAME": "...", "PASSWORD": "..." },
  "WLan_Entry0": { "WPAPSK": "..." },
  "WLan11ac_Entry0": { "WPAPSK": "..." },
  "Account_Entry0": { "web_passwd": "..." },
  "Account_TelnetEntry": { "telnet_passwd": "..." },
  "_smb": { "user": "...", "password": "..." },
  "_wan": {
    "ppp_mac": "...",
    "voice_mac": "...",
    "base_mac": "...",
    "gpon_serial": "..."
  }
}
```

Drift output masks these values. Without the file, credentials stay as
they are on the device.

## Common changes

Telnet on, port 56090, console account:

```nix
Account_TelnetEntry = { Active = "Yes"; telnet_active = "Yes"; telnet_port = "56090"; };
```

Bridge the internet PVC so R1 dials PPPoE (verify attribute names with
`show` first, and do this with serial attached):

```nix
Wan_PVC0_Entry0 = { WanMode = "Bridge"; BridgeMode = "PPPoE_Bridged"; LAN1 = "Yes"; NATENABLE = "Disabled"; ... };
```
