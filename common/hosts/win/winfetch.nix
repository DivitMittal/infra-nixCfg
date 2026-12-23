## Winfetch config for Windows hosts that install winfetch via Scoop.
## Deploys the sanitized Qezta ASCII logo to ~/.config/winfetch/qezta-logo.txt
## and loads it via $CustomAscii in config.ps1 (works in both Windows PowerShell
## 5.1 and pwsh 7 without System.Drawing or ANSI escape/backtick quoting bugs).
{
  self,
  config,
  lib,
  ...
}: let
  hasWinfetch = config.win.scoop.packages ? winfetch;
  qeztaLogo = import ./_qezta-logo.nix {inherit self lib;};
in {
  config = lib.mkIf hasWinfetch {
    win.files = {
      ".config/winfetch/qezta-logo.txt".text = qeztaLogo.text;
      ".config/winfetch/config.ps1".text = ''
        # Managed by nix-win — do not edit by hand.

        # Match rendered width of qezta-logo.txt so winfetch aligns info text
        # and -stripansi padding cleanly.
        $imgwidth = ${toString qeztaLogo.width}

        $qeztaLogoPath = Join-Path $env:USERPROFILE '.config\winfetch\qezta-logo.txt'
        if (Test-Path -LiteralPath $qeztaLogoPath) {
            $CustomAscii = [string[]]@(Get-Content -LiteralPath $qeztaLogoPath -Encoding UTF8)
        }

        @(
            "title"
            "dashes"
            "os"
            "computer"
            "kernel"
            "motherboard"
            "uptime"
            "pkgs"
            "pwsh"
            "resolution"
            "terminal"
            "cpu"
            "gpu"
            "memory"
            "disk"
            "blank"
            "colorbar"
        )
      '';
    };
  };
}
