# Behavioural tests for modules/hosts/darwin/* evaluated through nix-darwin.
{
  lib,
  pkgs,
  inputs,
  self,
}: let
  evalDarwin = module:
    (inputs.nix-darwin.lib.darwinSystem {
      inherit pkgs;
      modules = [
        self.darwinModules.default
        {
          system = {
            stateVersion = 6;
            primaryUser = "test";
          };
        }
        module
      ];
    }).config;

  fakeBin = name: pkgs.writeShellScriptBin name "";
  kanataPkg = fakeBin "kanata";
  trayPkg = fakeBin "kanata-tray";
  spotifydPkg = fakeBin "spotifyd";

  defaults = evalDarwin {};

  kanata = extra:
    evalDarwin {
      services.kanata =
        {
          enable = true;
          package = kanataPkg;
        }
        // extra;
    };

  trayWith = environment:
    evalDarwin {
      services.kanata-tray = {
        enable = true;
        package = trayPkg;
        inherit environment;
      };
    };
  tray = trayWith {KANATA_RSCROLL = "1";};

  spotifyd = evalDarwin {
    services.spotify-daemon = {
      enable = true;
      package = spotifydPkg;
      settings.global.bitrate = 320;
    };
  };

  egress = cfg: evalDarwin {networking.egress = cfg;};
  egressPackages = c: lib.filter (p: lib.getName p == "egress") c.environment.systemPackages;

  buster = cfg: (evalDarwin {system.daemonBuster = {enable = true;} // cfg;}).system.activationScripts.postActivation.text;
  ## Each loop is `for daemon_buster_svc in <services>; do` over one domain; a
  ## disable loop opens with bootout, a re-enable loop with enable.
  busterServices = verb: domain: script:
    lib.concatMap (
      m:
        if lib.isList m && lib.elemAt m 1 == domain && lib.elemAt m 2 == verb
        then lib.splitString " " (lib.elemAt m 0)
        else []
    ) (builtins.split "for daemon_buster_svc in ([^;]*); do[[:space:]]+daemon_buster_target=\"([^$]*)/[$]daemon_buster_svc\"[[:space:]]+/bin/launchctl (bootout|enable)" (plain script));
  disables = domain: svc: script: lib.elem svc (busterServices "bootout" domain script);
  enables = domain: svc: script: lib.elem svc (busterServices "enable" domain script);
  ## Store-path context must be dropped before regex matching.
  plain = builtins.unsafeDiscardStringContext;
  contains = needle: haystack: lib.hasInfix (plain needle) (plain haystack);
  matches = regex: s: builtins.match (plain regex) (plain s) != null;
in {
  ## ── egress ────────────────────────────────────────────────────────────────
  testEgressAbsentWithoutTunnels = {
    expr = egressPackages defaults;
    expected = [];
  };

  testEgressPassesTunnelsToTheScript = {
    expr =
      contains "EGRESS_TUNNELS='proton=/run/agenix/proton.conf warp=/w.conf:/w.key'"
      (lib.head (egressPackages (egress {
        tunnels = {
          proton.profile = "/run/agenix/proton.conf";
          warp = {
            profile = "/w.conf";
            privateKeyFile = "/w.key";
          };
        };
      }))).text;
    expected = true;
  };

  testEgressJobRunsOnlyWhileAConfigIsChosen = {
    expr = (egress {tunnels.warp.profile = "/w.conf";}).launchd.daemons.egress.serviceConfig.KeepAlive.PathState;
    expected = {"/var/run/egress/config" = true;};
  };

  testEgressRejectsUnknownProvider = {
    expr = lib.any (a: !a.assertion && lib.hasInfix "networking.egress" a.message) (egress {tunnels.nord.profile = "/n.conf";}).assertions;
    expected = true;
  };

  ## ── kanata ────────────────────────────────────────────────────────────────
  testKanataDisabledByDefault = {
    expr = defaults.launchd.daemons ? kanata;
    expected = false;
  };

  testKanataRunsPackageBinary = {
    expr = contains "${lib.getExe kanataPkg} --nodelay" (kanata {}).launchd.daemons.kanata.command;
    expected = true;
  };

  testKanataWithoutConfigOmitsCfgFlag = {
    expr = contains "--cfg" (kanata {}).launchd.daemons.kanata.command;
    expected = false;
  };

  testKanataWithConfigPassesCfgFlag = {
    expr = matches ".*--cfg /nix/store/[a-z0-9]+-kanata\\.kbd.*" (kanata {config = "(defsrc caps)";}).launchd.daemons.kanata.command;
    expected = true;
  };

  testKanataStartsKarabinerDaemon = {
    expr = (kanata {}).launchd.daemons.karabiner-daemon.serviceConfig.RunAtLoad;
    expected = true;
  };

  testKanataPassesEnvironment = {
    expr = (kanata {environment.FOO = "bar";}).launchd.daemons.kanata.serviceConfig.EnvironmentVariables.FOO or null;
    expected = "bar";
  };

  ## The daemon already runs as root, so it must not open a sudo path.
  testKanataInstallsNoSudoersRule = {
    expr = (kanata {}).environment.etc ? "sudoers.d/kanata";
    expected = false;
  };

  ## ── kanata-tray ───────────────────────────────────────────────────────────
  testKanataTrayDisabledByDefault = {
    expr = defaults.launchd.user.agents ? kanata-tray;
    expected = false;
  };

  testKanataTrayRunsRootLauncher = {
    expr = matches "/usr/bin/sudo -n /nix/store/[a-z0-9]+-kanata-tray-root" tray.launchd.user.agents.kanata-tray.command;
    expected = true;
  };

  ## The environment is baked into the launcher, so changing it changes the
  ## launcher's store path, and nothing is left for the caller to inject.
  testKanataTrayBakesEnvironmentIntoLauncher = {
    expr = {
      launcherChanges = tray.launchd.user.agents.kanata-tray.command != (trayWith {}).launchd.user.agents.kanata-tray.command;
      agentEnvironment = tray.launchd.user.agents.kanata-tray.environment;
    };
    expected = {
      launcherChanges = true;
      agentEnvironment = {};
    };
  };

  testKanataTrayInstallsSudoersRule = {
    expr = tray.environment.etc ? "sudoers.d/kanata-tray";
    expected = true;
  };

  ## ── spotify-daemon ────────────────────────────────────────────────────────
  testSpotifyDaemonDisabledByDefault = {
    expr = defaults.launchd.user.agents ? spotify-daemon;
    expected = false;
  };

  testSpotifyDaemonRunsPackageBinaryWithConfig = {
    expr = matches "${lib.escapeRegex (lib.getExe spotifydPkg)} --no-daemon --config-path /nix/store/[a-z0-9]+-spotifyd\\.toml" spotifyd.launchd.user.agents.spotify-daemon.script;
    expected = true;
  };

  ## ── daemon-buster ─────────────────────────────────────────────────────────
  testDaemonBusterDisabledByDefault = {
    expr = contains "daemon-buster:" defaults.system.activationScripts.postActivation.text;
    expected = false;
  };

  testDaemonBusterGroupsDefaultToKeep = {
    expr = lib.filterAttrs (_: v: v) defaults.system.daemonBuster.disable;
    expected = {};
  };

  testDaemonBusterNothingDisabledWithoutOptIn = {
    expr = contains "launchctl disable" (buster {});
    expected = false;
  };

  testDaemonBusterReEnablesKnownServicesByDefault = {
    expr = enables "gui/501" "com.apple.weatherd" (buster {});
    expected = true;
  };

  testDaemonBusterDisablesOptedInGroup = {
    expr = let
      s = buster {disable.weather = true;};
    in
      disables "gui/501" "com.apple.weatherd" s && !(enables "gui/501" "com.apple.weatherd" s);
    expected = true;
  };

  testDaemonBusterUsesSystemDomain = {
    expr = disables "system" "com.apple.adid" (buster {disable.advertising = true;});
    expected = true;
  };

  testDaemonBusterUsesPreLoginDomain = {
    expr = disables "user/205" "com.apple.geod" (buster {disable.location = true;});
    expected = true;
  };

  testDaemonBusterLeavesOtherGroupsAlone = {
    expr = disables "gui/501" "com.apple.weatherd" (buster {disable.advertising = true;});
    expected = false;
  };

  testDaemonBusterCarveOutWins = {
    expr = let
      s = buster {
        disable.location = true;
        extra.enable = ["com.apple.CoreLocationAgent"];
      };
    in {
      carvedOut = disables "gui/501" "com.apple.CoreLocationAgent" s;
      reEnabled = enables "gui/501" "com.apple.CoreLocationAgent" s;
      siblingStillDisabled = disables "gui/501" "com.apple.navd" s;
    };
    expected = {
      carvedOut = false;
      reEnabled = true;
      siblingStillDisabled = true;
    };
  };

  testDaemonBusterExtraDisable = {
    expr = disables "system" "com.example.custom" (buster {extra.disable.system = ["com.example.custom"];});
    expected = true;
  };

  testDaemonBusterDeduplicatesServices = {
    expr = let
      ## com.apple.dprivacyd appears twice in analytics (user + system) and once
      ## more via extra; within one domain it must be disabled exactly once.
      s = buster {
        disable.analytics = true;
        extra.disable.user = ["com.apple.dprivacyd"];
      };
    in
      lib.count (svc: svc == "com.apple.dprivacyd") (busterServices "bootout" "gui/501" s);
    expected = 1;
  };
}
