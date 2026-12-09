## L2 — Windows boot slot on the dual-boot machine (user: vanee).
## Ported from playbooks-4-windows' hosts/L2/{main,packages}.yml.
##
## No win.files dotfiles are declared here: home/vanee/ in
## playbooks-4-windows was still empty at migration time (wezterm/tridactyl/
## whkd were disabled there too, and no vanee-specific fastfetch config
## existed despite the Ansible task having no feature gate — a pre-existing
## gap, not something this migration introduced). Add files under ./files/
## and wire them into win.files here once vanee's dotfiles exist.
{inputs, ...}: {
  win.user.name = "vanee";

  # vanee's Windows-side apps, from what was installed on 2026-11-19. CLI
  # toolchains that were also installed here (node, bun, uv, rust,
  # ripgrep, lazygit, yazi, croc, ouch, ffmpeg, claude-code, codex) are
  # declared in WSL instead: hosts/nixos/L2W. Not declared, and left as is:
  # apm and warp (purpose unclear; scoop `warp` is dgiagio's single-binary
  # packer, not Cloudflare WARP), firefox and
  # epic-games-launcher (their scoop installs had failed). OpenSSH is
  # declared in ./sshd.nix. Cloudflare WARP
  # was the WireGuard.WireGuard winget package + a wgcf profile
  # (utils/provision_l2_warp.sh), no WARP app; both are commented out below.
  win.scoop.buckets = {
    nonportable = "https://github.com/ScoopInstaller/Nonportable";
    games = "https://github.com/ScoopInstaller/Games";
  };
  win.scoop.packages = {
    # Shell and terminal integration
    clink.bucket = "main";
    atuin.bucket = "main";
    zoxide.bucket = "main";
    neovim.bucket = "main"; # git's core.editor on Windows
    gh.bucket = "main"; # Windows-side git auth
    winfetch.bucket = "main";

    # Desktop tools
    autohotkey.bucket = "extras";
    espanso.bucket = "main";
    powertoys.bucket = "extras";
    windhawk.bucket = "extras";
    lively.bucket = "extras";
    trafficmonitor.bucket = "extras";
    files-np.bucket = "nonportable";
    hwinfo.bucket = "extras";

    # Apps
    kicad.bucket = "extras";
    zoom.bucket = "extras";
    steam.bucket = "games";

    # Networking and sync
    # Tailscale moved to a headless tailscaled inside L2W
    # (hosts/nixos/L2W/tailscale.nix), so the Windows GUI app is no longer
    # installed. Kept here so it can be restored if the WSL daemon is dropped.
    # tailscale.bucket = "extras";
    syncthing.bucket = "main";
    # Cloudflare WARP without the WARP app: the official WireGuard client
    # (winget WireGuard.WireGuard, below) runs a wgcf free-account profile.
    # scoop's nonportable wireguard-np is not used: its installer hook races
    # (Stop-Process on an already-exited wireguard.exe) and fails the import.
    # wireguard-np.bucket = "nonportable";
  };

  # wgcf/WARP tunnel retired along with the Windows-side networking stack;
  # the profile and installer remain in utils/provision_l2_warp.sh and
  # infra-nixCfg-secrets network/L2-warp-profile.age.
  # win.winget.packages."WireGuard.WireGuard" = {};

  windot = {
    gitFullName = inputs.infra-nixCfg-secrets.user.userFullName;
    gitEmail = inputs.infra-nixCfg-secrets.user.email.dev;
    gitSigningKey = null;

    isLaptop = true;
  };

  # Rex has no Windows build: the server runs in L2W's NixOS-WSL
  # (hosts/nixos/L2W/rex.nix) and this shim forwards `rex` to it.
  win.powershell.profile = ''
    function rex { wsl.exe -d NixOS -u vanee --exec /usr/bin/env REX_RUNTIME_DIR=/run/rex /run/current-system/sw/bin/rex @args }
  '';

  # WSL stops an idle distro (and with it the Rex server and its sessions)
  # once no wsl.exe client is attached. Keep it up until Windows shuts down.
  win.files.".wslconfig".text = ''
    [general]
    instanceIdleTimeout=-1

    [wsl2]
    vmIdleTimeout=-1
  '';

  # Lets `ssh L1` reach L1 (hosts/darwin/L1/services/ssh.nix) as div. Only
  # the alias is declarative — nix-win can't deploy the matching private key
  # without committing it to the store (never do that; see .config/git/ignore
  # in common/hosts/win/dotfiles.nix). Seed it once with
  # utils/provision_l2_ssh_key.sh, run from a box that already holds the
  # shared homelab identity (L1, T2, T3, ...).
  win.files.".ssh/config".text = ''
    Host L1
      HostName 192.168.2.4
      User div
      IdentityFile ~/.ssh/id_ed25519
      IdentitiesOnly yes
      StrictHostKeyChecking accept-new
  '';
}
