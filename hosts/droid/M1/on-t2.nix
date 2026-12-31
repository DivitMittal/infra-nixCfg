# `on-t2 APP [ARG...]`: run a Linux app on T2 and open its window here, plus drawer entries.
# T2 has the full GUI home (home/configurations.nix), so nothing is installed for this but
# waypipe (hosts/nixos/T2/T2.nix).
_: {
  home-manager.config = {pkgs, ...}: {
    home.packages = [
      (pkgs.writeShellApplication {
        name = "on-t2";
        runtimeInputs = [pkgs.waypipe pkgs.openssh];
        text = ''
          if [ $# -eq 0 ]; then
            echo "usage: on-t2 APP [ARG...]" >&2
            exit 2
          fi

          # The launcher's Wayland display. The drawer hides it from apps while the launcher
          # is set to X11, so go by the socket rather than the variable.
          socket=''${HOME%/*}/usr/tmp/wayland-0
          if [ -S "$socket" ]; then
            export WAYLAND_DISPLAY=$socket
          elif [ -z "''${WAYLAND_DISPLAY:-}" ]; then
            echo "on-t2: no Wayland display. In the launcher, set Linux apps open in: Windows" >&2
            exit 1
          fi

          # The address, not T2.lan: it also works away from home, through T1's subnet route.
          # A link that stays dead for two minutes ends the app; shorter gaps are ridden out.
          exec waypipe --no-gpu --compress zstd --title-prefix "T2: " ssh \
            -i "$HOME/.ssh/agenix/id_ed25519" \
            -o StrictHostKeyChecking=accept-new \
            -o ConnectTimeout=10 -o ServerAliveInterval=15 -o ServerAliveCountMax=8 \
            div@192.168.2.171 env XDG_SESSION_TYPE=wayland "''${@@Q}"
        '';
      })
    ];

    xdg.desktopEntries.on-t2-sioyek = {
      name = "sioyek (T2)";
      genericName = "PDF viewer";
      # Without --new-instance it opens in whatever sioyek T2 already has running.
      exec = "on-t2 sioyek --new-instance";
      categories = ["Office" "Viewer"];
    };
  };
}
