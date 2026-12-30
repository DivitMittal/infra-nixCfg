{
  common-on,
  common-permissions,
  common-actions,
  environment,
  attic,
  ...
}: {
  flake.actions-nix.workflows.".github/workflows/flake-check.yml" = {
    on = common-on;
    jobs.checking-flake = {
      permissions = common-permissions;
      inherit environment;
      steps =
        common-actions
        ++ [
          {
            # The router images are evaluated from package lists that OpenWrt
            # rewrites in place, so a pinned list is gone after the next
            # rewrite. Store it while it is still up; later runs then get it
            # from attic. Optional: flake check below reports real failures.
            name = "Keep the pinned OpenWrt package lists in attic";
            "if" = "steps.attic_setup.outputs.ready == 'true'";
            timeout-minutes = 10;
            continue-on-error = true;
            run = ''
              for lists in openwrt-package-lists immortalwrt-package-lists; do
                if ! out=$(nix build --no-link --print-out-paths ".#$lists" $LOCAL_OVERRIDES); then
                  echo "::warning::$lists: a pinned list is neither upstream nor in attic; update the imagebuilder input"
                elif ! attic push ${attic.remote}:${attic.cache} "$out"; then
                  echo "::warning::$lists: attic push failed"
                fi
              done
            '';
          }
          {
            # Not `--all-systems --no-build`: --no-build runs read-only, so drv
            # and source paths are never written and anything needing their
            # references fails "path ... is not valid" (NixOS/nix#15448; hit by
            # apps.<system>.tty). Other systems are covered by eval.yml, which
            # evaluates every configuration on its own native runner.
            name = "Run nix flake check";
            run = "nix -vL flake check $LOCAL_OVERRIDES";
          }
          {
            # The Nix test suites (flake/checks/tests.nix). Runs even when
            # flake check fails, so their results are never hidden behind it.
            name = "Run nix-unit tests";
            "if" = "!cancelled()";
            run = ''
              rev=$(jq -r '.nodes[.nodes.root.inputs.nixpkgs].locked.rev' flake.lock)
              nix shell "github:NixOS/nixpkgs/$rev#nix-unit" --command \
                nix-unit --flake .#tests.systems.x86_64-linux $LOCAL_OVERRIDES
            '';
          }
        ];
    };
  };
}
