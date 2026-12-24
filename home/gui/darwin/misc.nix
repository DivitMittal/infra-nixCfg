{
  pkgs,
  lib,
  hostPlatform,
  ...
}: {
  home.packages = lib.attrsets.attrValues (
    {
      inherit
        (pkgs.brewCasks)
        pearcleaner # macOS all-in-one cleaner
        hiddenbar # hide menubar items
        hot # CPU temperature monitor for menubar
        stats # macOS system monitor in menubar (CPU/GPU/mem/disk/sensors)
        linearmouse # mouse/trackpad customization
        music-decoy # prevent macOS Music from auto-launching on media keys
        finetune # audio fine-tuning and volume control
        #gswitch # MUX switcher (using pmset instead)
        #bluesnooze # turns bluetooth off when asleep
        #aldente # Battery Management
        #licecap # Screen GIF capture for showcasing
        #keycastr # Keystroke visualizer
        #brilliant # Screen Anotation Tool
        ;
      inherit
        (pkgs.customDarwin)
        Spaceman-bin # spaces in menubar for macOS (ruittenb fork)
        menubar-dock-bin # macOS dock in menubar
        LiveWallpaperMacOS-bin # Live wallpaper for macOS
        BattOpt-bin # battery charge limiter (GUI + `battopt` CLI)
        displayplacer # display layout CLI: resolution, HiDPI scaling, rotation, arrangement
        edid-decode # monitor EDID decoder (pipe in `ioreg -lw0` IODisplayEDID hex)
        hidpi-override # add HiDPI sizes to displays lacking them (one-key-hidpi replacement)
        iSMC # Apple SMC CLI (temperature, fans, battery, power, voltage, current; Intel + Apple Silicon)
        #MultiSoundChanger-bin # aggregate-output volume control in menubar
        #Iris-bin # Webcam mirror
        #LosslessSwitcher-bin # Lossless audio toggle in menubar
        ;
    }
    // lib.optionalAttrs hostPlatform.isx86_64 {
      VoltageShift = pkgs.customDarwin.VoltageShift; # Intel-only undervolting CLI
      smc = pkgs.customDarwin.smc; # Intel-only SMC fan/temp reading CLI
      ddcctl = pkgs.customDarwin.ddcctl; # external monitor brightness/volume/input over DDC (Intel)
    }
    // lib.optionalAttrs hostPlatform.isAarch64 {
      inherit (pkgs) m1ddc; # external monitor brightness/volume/input over DDC (Apple Silicon)
    }
  );

  ## Kept on Homebrew:
  ## - macs-fan-control moves itself to /Applications and installs a privileged
  ##   SMC helper, which brew-nix can't handle.
  ## - keeforge lives in its own tap (not core homebrew-cask / pkgs.brewCasks)
  ##   and ships an AuthenticationServices AutoFill/passkey extension that macOS
  ##   registers from a real bundle in /Applications (not linkApps trampolines).
  ##   Backed by ~/Sync/passkeys.kdbx (PassKeeZ on Linux, Keepass2Android on Android).
  ## (wezterm@nightly is declared by term-nixCfg's wezterm module.)
  homebrew.taps = [
    {
      name = "keeforge/tap";
      repo = "https://github.com/KeeForge/homebrew-tap";
    }
  ];

  homebrew.casks = [
    "macs-fan-control" # fan speed control & temperature monitor
    "keeforge/tap/keeforge" # KeePass client & macOS AutoFill/passkey credential provider
  ];

  homebrew.mas = [
    # {
    #   name = "Plash"; # website as desktop wallpaper
    #   id = 1494023538;
    # }
  ];
}
