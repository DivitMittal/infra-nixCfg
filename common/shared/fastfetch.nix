## Shared fastfetch option layer, consumed by both Home Manager
## (home/tty/ascii/fastfetch.nix) and nix-win (hosts/win/L1/main.nix).
{
  config,
  lib,
  ...
}: let
  cfg = config.shared.fastfetch;
in {
  options.shared.fastfetch = {
    logo = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = {};
      description = ''
        Host-specific fastfetch logo configuration. Home Manager points at a
        store-path image for iTerm/WezTerm, while Windows cannot resolve
        /nix/store paths and uses a builtin logo.
      '';
    };

    settings = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      description = "Rendered fastfetch configuration attrset.";
    };
  };

  config.shared.fastfetch.settings = {
    inherit (cfg) logo;
    display = {
      pipe = false;
      hideCursor = false;
      separator = " -➜❯ ";
      brightColor = true;
      constants = [
        "───────────────────----────────"
      ];
      color = {
        keys = "light_magenta";
        separator = "light_white";
        title = "white";
        output = "light_white";
      };
      key = {
        type = "both";
        paddingLeft = 0;
      };
      size = {
        binaryPrefix = "iec";
        ndigits = 2;
      };
      temp = {
        unit = "C";
        ndigits = 0;
      };
      percent = {
        type = 9;
        ndigits = 0;
      };
      freq = {
        ndigits = 2;
      };
    };

    modules = [
      {
        type = "Custom";
        format = "┌{$1}─────{$1}┐";
      }
      {
        type = "OS";
        keyColor = "light_blue";
      }
      {
        type = "Kernel";
        keyColor = "light_blue";
      }
      {
        type = "Terminal";
        keyColor = "light_green";
      }
      {
        type = "TerminalFont";
        key = "Font";
        keyColor = "light_green";
      }
      {
        type = "CPU";
        temp = true;
        keyColor = "light_red";
        format = "{1} @ {#4;35}{8}{#}";
      }
      {
        type = "processes";
        keyColor = "light_red";
      }
      {
        type = "GPU";
        temp = true;
        keyColor = "light_magenta";
        format = "{2} @ {#4;35}{4}{#}";
      }
      {
        type = "Memory";
        key = "RAM";
        keyColor = "light_yellow";
      }
      {
        type = "Swap";
        keyColor = "light_yellow";
      }
      {
        type = "LocalIP";
        keyColor = "light_cyan";
      }
      {
        type = "Custom";
        format = "└{$1}─────{$1}┘";
      }
      {
        type = "Custom";
        format = "The Qezta torus logo™, including its animated version, is a trademark of Qezta (OPC) Pvt. Ltd.";
      }
    ];
  };
}
