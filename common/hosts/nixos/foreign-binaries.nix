# Run foreign binaries and scripts without patching them.
#
# Learned from nixarchy: nix-ld (enabled in misc.nix) only fixes the ELF
# interpreter. envfs completes it by populating /usr/bin and /bin on demand
# from the caller's PATH, so `#!/usr/bin/env python3`, `#!/bin/bash` and
# hard-coded /usr/bin paths in downloaded tooling resolve. AppImages get the
# binfmt handler so `./Foo.AppImage` just works.
#
# Skipped on WSL: NixOS-WSL manages /bin and /usr/bin itself for interop.
{
  config,
  lib,
  ...
}: let
  isWSL = config.wsl.enable or false;
in
  lib.mkIf (!isWSL) {
    services.envfs.enable = lib.mkDefault true;

    programs.appimage = {
      enable = lib.mkDefault true;
      binfmt = lib.mkDefault true;
    };
  }
