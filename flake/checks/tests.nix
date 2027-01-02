# Test suites.
#
# Nix suites (tests/*.nix) run under nix-unit from `tests.systems.<system>`,
# one group per file. nix-unit evaluates every test on its own, so a failing or
# throwing test is reported by name next to the rest instead of aborting the
# run. It is its own evaluator and can't run inside a check derivation without
# refetching all of this flake's inputs, so it isn't a `checks` entry: CI's
# flake-check job runs it as a separate step on x86_64-linux, and the devshell's
# `unit-tests` runs it for the current system:
#   nix-unit --flake .#tests.systems.x86_64-linux
#
# Shell suites (tests/shell/*.bats) and shellcheck stay builds under `checks`,
# so `nix flake check` covers them. One at a time:
#   nix build .#checks.<system>.shell-tests
{
  config,
  inputs,
  lib,
  self,
  withSystem,
  ...
}: let
  suitesFor = system:
    withSystem system ({pkgs, ...}: let
      args = {inherit lib pkgs inputs self;};
      suite = file: import file (builtins.intersectAttrs (lib.functionArgs (import file)) args);
    in {
      lib = suite ../../tests/lib.nix;
      hosts = suite ../../tests/hosts.nix;
      packages = suite ../../tests/packages.nix;
      modules-home = suite ../../tests/modules-home.nix;
      homelab-storage = suite ../../tests/homelab-storage.nix;
      k3s-apps = suite ../../tests/k3s-apps.nix;
      mon1-monitoring = suite ../../tests/mon1-monitoring.nix;
      systemd-lint = suite ../../tests/systemd-lint.nix;
      ## Eval-only, so Linux evaluates it against aarch64-darwin pkgs: CI runs
      ## nix-unit on a Linux runner, so a darwin-only suite would never run there.
      modules-darwin =
        if pkgs.stdenv.hostPlatform.isDarwin
        then suite ../../tests/modules-darwin.nix
        else withSystem "aarch64-darwin" ({pkgs, ...}: import ../../tests/modules-darwin.nix (args // {inherit pkgs;}));
    });
in {
  flake.tests.systems = lib.genAttrs config.systems suitesFor;

  perSystem = {pkgs, ...}: let
    scripts = lib.fileset.toSource {
      root = ../../.;
      fileset = lib.fileset.unions [../../utils ../../tests/shell];
    };
  in {
    checks = {
      shellcheck = pkgs.runCommandLocal "shellcheck" {nativeBuildInputs = [pkgs.shellcheck];} ''
        cd ${scripts}
        shellcheck --severity=warning --external-sources --source-path=utils utils/*.sh utils/win/*.sh tests/shell/*.bash
        touch $out
      '';

      shell-tests = pkgs.runCommandLocal "shell-tests" {nativeBuildInputs = [pkgs.bats pkgs.git pkgs.jq];} ''
        export HOME=$TMPDIR
        bats --print-output-on-failure ${scripts}/tests/shell
        touch $out
      '';

      tests-aqua = import ../../tests/aqua.nix {inherit pkgs;};
      tests-aqua-updater = pkgs.runCommandLocal "tests-aqua-updater" {nativeBuildInputs = [pkgs.python3];} ''
        cd ${lib.fileset.toSource {
          root = ../../.;
          fileset = lib.fileset.unions [../../utils/update-aqua-manifest.py ../../tests/test_aqua_manifest.py ../../tests/fixtures];
        }}
        python3 -B tests/test_aqua_manifest.py
        touch $out
      '';
      tests-deferred-apps = import ../../tests/deferred-apps.nix {inherit inputs pkgs;};
    };
  };
}
