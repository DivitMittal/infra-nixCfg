# T2 — the highest-spec t640: Linux GUI box and the main agent runner.
# "AI" here means API-backed agents (Claude Code, Codex, ...) that need spare
# cores and RAM, not local inference; host tuning for that is in
# hosts/nixos/_homelab/agents.nix, the agent CLIs come from ai-nixCfg via the
# full home-manager profile (home/default.nix). The Sway session comes from
# the shared desktop layer (common/hosts/nixos/desktop.nix lists T2).
{pkgs, ...}: {
  # Vega 3 iGPU, for the Sway session.
  hardware.graphics.enable = true;

  # T2's half of `on-t2` (hosts/droid/M1/on-t2.nix), which opens apps from this box on M1.
  # Nothing listens for it: M1's ssh starts waypipe as div.
  environment.systemPackages = [pkgs.waypipe];

  # Lan Mouse's wlroots backend needs a keyboard keymap even when the desk
  # has no physical input devices attached to this box.
  programs.ydotool.enable = true;

  # Lan Mouse peer listener (common/shared/lan-mouse.nix); Home Manager cannot
  # open NixOS firewall ports directly.
  networking.firewall.interfaces.enp2s0f0.allowedUDPPorts = [4242];
}
