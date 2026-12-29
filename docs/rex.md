# Rex personal servers

Rex (terminal multiplexer) runs as a **personal systemd user service** on
T2, T3, VPS0, VPS1 and VPS2, via the official `homeManagerModules.default`
from the prebuilt Rex flake.

## Layout

| Piece                              | File                                                           |
| ---------------------------------- | -------------------------------------------------------------- |
| Flake input `rex` (pinned)         | `flake.nix`, `flake.lock`                                      |
| HM service (`services.rex.enable`) | `home/tty/_rex-server.nix`, wired in `home/configurations.nix` |
| Linger for VPS0-2                  | `hosts/nixos/_rex-linger.nix`, wired in `hosts/nixos/enum.nix` |
| Linger for T2/T3                   | already in `hosts/nixos/_homelab/agents.nix`                   |

- No shared/system `nixosModules.default` server and no Rex login server: one
  user, so each host runs only the personal server.
- Listens only on the default per-user Unix socket. No `extraListen`, no
  Tailscale node, no firewall changes. Reach it over existing SSH, e.g.
  `ssh -t T3 rex`.

## T3 listener for RexPocket (M1)

T3 also listens on `192.168.2.8:7297` (LAN), plaintext with `allowAnonymous`,
via `home/tty/_rex-lan.nix`. Away from home M1 reaches it through T1's tailnet
subnet route (which SNATs to `192.168.2.3`). `hosts/nixos/T3/rex-lan.nix`
restricts the port on T3's firewall to M1 (`192.168.2.7`) and T1
(`192.168.2.3`). RexPocket's host list is written by
`nix run .#m1-rexpocket -- --serial SERIAL apply` (see
`modules/rexpocket.nix` in nix-android-extensions). After `hts` + `hms` on T3, run
`systemctl --user restart rex` once (ends sessions) to start the listener.

## T1 (excluded)

T1 is the router (router VM, WAN-facing). It gets no Rex server: it is not
a workload box, extra long-lived user processes there add risk with no need,
and SSH into T1 to administer it works without Rex. Revisit only if T1 ever
needs persistent interactive sessions; then reuse `home/tty/_rex-server.nix` and
the linger module rather than adding listeners.

## Deployment (not done automatically)

1. Host first (linger): `deploy .#VPS0` (etc.) or `hts` on the box.
   T2/T3 need no host change.
2. Home: `deploy .#VPS0-home` (etc.) or `hms` on T2/T3.
3. `home-manager switch` does not restart a running server. First start:
   `systemctl --user start rex`; after upgrades:
   `systemctl --user restart rex` (ends sessions).
4. Check: `systemctl --user status rex`, `rex server status`,
   `loginctl show-user $USER -p Linger`.

## Pin limitations

- Pinned to immutable `preview/0.1.0-preview.25` (commit `b070aae6`).
  `preview.tar.gz` is a moving alias, so the URL names the version.
  Bump: edit the URL version, `nix flake lock --update-input rex`.
- Preview channel: pre-release, may change behaviour between pins.
- Prebuilt binaries exist only for x86_64-linux, aarch64-linux,
  aarch64-darwin. VPS0 is aarch64 (covered). x86_64-darwin (L1) has no
  package, so Rex is not added to L1's profile.
- `services.rex` is Linux-only (asserts).

## Windows desktop (`L1`, `L2`) & L2W server

Rex Desktop for Windows (preview channel) is installed declaratively on every
Windows host via `nix-win`:

| Piece                                          | File                               |
| ---------------------------------------------- | ---------------------------------- |
| Versioned binary pin (`rex-windows-x86_64`)    | `pkgs/nvfetcher.toml`              |
| `win.packages.rex-desktop` + Start Menu `.lnk` | `common/hosts/win/rex-desktop.nix` |
| System `services.rex` running as `vanee` (L2W) | `hosts/nixos/L2W/rex.nix`          |
| pwsh `rex` shim + `.wslconfig` keepalive (L2)  | `hosts/win/L2/main.nix`            |

- `Rex-<ver>-x64.exe` is a standalone native executable (`rexapp.exe`) tracked
  from the Sparkle `appcast.xml` on `dl.superlogical.com`. `nix-win` places it
  at `%LOCALAPPDATA%\rex-desktop\bin\rexapp.exe` (on user `PATH`) and creates
  `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Rex.lnk`. Disable per host
  with `windot.rexDesktop.enable = false;`.
- L2's `rex` CLI/server shim still targets the Linux server inside L2W:
  uses the NixOS module (not the HM user service) so systemd starts it at
  distro boot without linger. Socket `/run/rex/server.sock`, mode 0600, no
  TCP or Tailscale listener. `REX_RUNTIME_DIR=/run/rex` points clients at it.
- `.wslconfig` disables WSL's idle shutdown so sessions survive with no
  `wsl.exe` attached. Takes effect after `wsl --shutdown`.
- Deploy: `nixos-rebuild switch --flake .#L2W` inside WSL, then nix-win
  switch on Windows. Check with `rex server status` from pwsh.
