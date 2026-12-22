## Reusable Windows Firewall module.
## Converges inbound Allow rules in a dedicated rule group (`nix-win` by
## default), enables Domain/Private/Public profiles, and removes Windows'
## "allow on public networks" prompt-generated Block rules using native
## PowerShell 7 NetSecurity cmdlets (no PS 5.1 / WinRM NetworkingDsc).
{
  config,
  lib,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.windot.firewall;

  psSingleQuote = s: "'${lib.replaceStrings ["'"] ["''"] s}'";
  psArray = items: "@(" + lib.concatMapStringsSep ", " psSingleQuote items + ")";

  overlapping = builtins.attrNames (builtins.intersectAttrs cfg.allowPrograms cfg.allowPorts);

  ruleName = label: "${cfg.group} ${label}";
  displayName = label: "${cfg.group}: ${label}";

  programRuleCall = label: rule: let
    remote =
      if rule.remoteAddress != null
      then rule.remoteAddress
      else cfg.trustedCidrs;
    profileStr = lib.concatStringsSep ", " rule.profiles;
  in ''
    Sync-NixWinFirewallRule -Name ${psSingleQuote (ruleName label)} -DisplayName ${psSingleQuote (displayName label)} -Group ${psSingleQuote cfg.group} -Profile ${psSingleQuote profileStr} -RemoteAddress ${psArray remote} -Program ${psSingleQuote rule.program}
  '';

  portRuleCall = label: rule: let
    remote =
      if rule.remoteAddress != null
      then rule.remoteAddress
      else cfg.trustedCidrs;
    profileStr = lib.concatStringsSep ", " rule.profiles;
    ports = map toString rule.ports;
  in ''
    Sync-NixWinFirewallRule -Name ${psSingleQuote (ruleName label)} -DisplayName ${psSingleQuote (displayName label)} -Group ${psSingleQuote cfg.group} -Profile ${psSingleQuote profileStr} -RemoteAddress ${psArray remote} -Protocol ${psSingleQuote rule.protocol} -LocalPort ${psArray ports}
  '';

  desiredRuleNames =
    (map ruleName (builtins.attrNames cfg.allowPrograms))
    ++ (map ruleName (builtins.attrNames cfg.allowPorts));

  promptBlockPrograms = lib.unique cfg.promptBlockPrograms;
in {
  options.windot.firewall = {
    enable = mkEnableOption "Windows Firewall management";

    group = mkOption {
      type = types.str;
      default = "nix-win";
      description = "Firewall rule group name used for all managed rules.";
    };

    enableProfiles = mkOption {
      type = types.bool;
      default = true;
      description = "Ensure Domain, Private, and Public Windows Firewall profiles are enabled.";
    };

    trustedCidrs = mkOption {
      type = types.listOf types.str;
      default = ["LocalSubnet"];
      example = ["192.168.2.0/24" "100.64.0.0/10"];
      description = "Default remote addresses/CIDRs allowed by managed inbound rules.";
    };

    allowPrograms = mkOption {
      type = types.attrsOf (types.submodule {
        options = {
          program = mkOption {
            type = types.str;
            description = "Absolute path of the executable allowed to receive inbound traffic.";
          };
          remoteAddress = mkOption {
            type = types.nullOr (types.listOf types.str);
            default = null;
            description = "Remote addresses/CIDRs; defaults to windot.firewall.trustedCidrs.";
          };
          profiles = mkOption {
            type = types.listOf (types.enum ["Any" "Domain" "Private" "Public"]);
            default = ["Any"];
            description = "Firewall profiles the rule applies to.";
          };
        };
      });
      default = {};
      description = "Inbound Allow rules matched by executable path, keyed by short rule label.";
    };

    allowPorts = mkOption {
      type = types.attrsOf (types.submodule {
        options = {
          ports = mkOption {
            type = types.listOf (types.either types.port types.str);
            description = "Local port numbers or port strings to allow inbound.";
          };
          protocol = mkOption {
            type = types.enum ["TCP" "UDP"];
            default = "TCP";
            description = "Transport protocol for the port rule.";
          };
          remoteAddress = mkOption {
            type = types.nullOr (types.listOf types.str);
            default = null;
            description = "Remote addresses/CIDRs; defaults to windot.firewall.trustedCidrs.";
          };
          profiles = mkOption {
            type = types.listOf (types.enum ["Any" "Domain" "Private" "Public"]);
            default = ["Any"];
            description = "Firewall profiles the rule applies to.";
          };
        };
      });
      default = {};
      description = "Inbound Allow rules matched by local port, keyed by short rule label.";
    };

    promptBlockPrograms = mkOption {
      type = types.listOf types.str;
      default = [];
      description = ''
        Executable paths whose Windows "allow on public networks" prompt-generated
        Block rules are removed so Allow rules take effect.
      '';
    };
  };

  config = mkIf cfg.enable {
    win.activationScripts.firewall = {
      deps = ["dsc"];
      text =
        lib.throwIf (overlapping != [])
        "windot.firewall: duplicate rule label(s) in both allowPrograms and allowPorts: ${lib.concatStringsSep ", " overlapping}"
        ''
          Write-Host "nix-win: converging Windows Firewall rules..." -ForegroundColor Cyan
          function Sync-NixWinFirewallRule {
              param(
                  [Parameter(Mandatory)] [string] $Name,
                  [Parameter(Mandatory)] [string] $DisplayName,
                  [Parameter(Mandatory)] [string] $Group,
                  [Parameter(Mandatory)] [string] $Profile,
                  [Parameter(Mandatory)] [string[]] $RemoteAddress,
                  [string] $Program,
                  [string] $Protocol,
                  [string[]] $LocalPort
              )
              $existing = @(Get-NetFirewallRule -Name $Name -PolicyStore PersistentStore -ErrorAction SilentlyContinue)
              $recreate = $false
              if ($existing.Count -gt 1) {
                  $recreate = $true
              } elseif ($existing.Count -eq 1) {
                  if ($existing[0].Group -ne $Group) {
                      $recreate = $true
                  } else {
                      $appFilter = Get-NetFirewallApplicationFilter -AssociatedNetFirewallRule $existing[0]
                      $portFilter = Get-NetFirewallPortFilter -AssociatedNetFirewallRule $existing[0]
                      if ($Program -and $portFilter.Protocol -and $portFilter.Protocol -ne 'Any') {
                          $recreate = $true
                      } elseif (-not $Program -and $appFilter.Program -and $appFilter.Program -ne 'Any') {
                          $recreate = $true
                      }
                  }
              }
              if ($recreate) {
                  $existing | Remove-NetFirewallRule
                  $existing = @()
              }

              $common = @{
                  Enabled       = 'True'
                  Action        = 'Allow'
                  Direction     = 'Inbound'
                  Profile       = $Profile
                  RemoteAddress = $RemoteAddress
              }
              if ($Program) {
                  $common.Program = $Program
              } else {
                  $common.Protocol  = $Protocol
                  $common.LocalPort = $LocalPort
              }

              if ($existing.Count -eq 0) {
                  New-NetFirewallRule -Name $Name -DisplayName $DisplayName -Group $Group -PolicyStore PersistentStore @common | Out-Null
              } else {
                  Set-NetFirewallRule -Name $Name -NewDisplayName $DisplayName -PolicyStore PersistentStore @common | Out-Null
              }
          }

          ${lib.concatStrings (lib.mapAttrsToList programRuleCall cfg.allowPrograms)}${lib.concatStrings (lib.mapAttrsToList portRuleCall cfg.allowPorts)}
          $nixWinDesiredRules = ${psArray desiredRuleNames}
          $nixWinStaleRules = @(
              Get-NetFirewallRule -Group ${psSingleQuote cfg.group} -PolicyStore PersistentStore -ErrorAction SilentlyContinue |
                  Where-Object { $nixWinDesiredRules -notcontains $_.Name }
          )
          if ($nixWinStaleRules.Count -gt 0) {
              Write-Host ("nix-win: removing {0} stale firewall rule(s) in group {1}..." -f $nixWinStaleRules.Count, ${psSingleQuote cfg.group}) -ForegroundColor Cyan
              $nixWinStaleRules | Remove-NetFirewallRule
          }
          ${lib.optionalString (promptBlockPrograms != []) ''
            # Dismissing Windows' network prompt records Block rules under generated
            # names, and Block wins over any Allow. -contains compares paths
            # case-insensitively, matching Windows path semantics.
            $nixWinPromptBlockPrograms = ${psArray promptBlockPrograms}
            $nixWinPromptBlocks = @(
                Get-NetFirewallApplicationFilter -PolicyStore PersistentStore |
                    Where-Object { $nixWinPromptBlockPrograms -contains $_.Program } |
                    Get-NetFirewallRule -ErrorAction SilentlyContinue |
                    Where-Object { $_.Action -eq 'Block' }
            )
            if ($nixWinPromptBlocks.Count -gt 0) {
                Write-Host "nix-win: removing $($nixWinPromptBlocks.Count) Windows Firewall prompt Block rule(s)..." -ForegroundColor Cyan
                $nixWinPromptBlocks | Remove-NetFirewallRule
            }
          ''}${lib.optionalString cfg.enableProfiles ''
            Write-Host "nix-win: enabling Windows Firewall on every profile..." -ForegroundColor Cyan
            Set-NetFirewallProfile -Profile Domain,Private,Public -Enabled True
          ''}
        '';
    };

    # Converge firewall rules and clear prompt Block rules before daemons restart.
    win.activationScripts.serviceReloads.deps = ["firewall"];
  };
}
