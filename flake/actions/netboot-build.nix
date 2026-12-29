{
  ghaPins,
  common-permissions,
  common-post-actions,
  environment,
  ...
}: {
  # Builds the t1-netboot PXE bundle (kernel, initrd, iPXE binaries + script;
  # flake/packages/netboot.nix) on a Linux runner and uploads it as an artifact, so a
  # Mac on the LAN can serve it with `nix run .#pxe-serve-darwin`. The push
  # trigger lets it run from a feature branch, since workflow_dispatch only
  # works once the workflow is on the default branch.
  flake.actions-nix.workflows.".github/workflows/netboot-build.yml" = {
    on = {
      workflow_dispatch = {};
      push = {
        # GitHub ignores `paths` for tag pushes, so without a branch filter every
        # tag (e.g. hts's host-buildable-*) would build the bundle.
        branches = ["**"];
        paths = [
          "flake/packages/netboot.nix"
          ".github/workflows/netboot-build.yml"
          "hosts/netboot/**"
          "common/hosts/netboot/**"
        ];
      };
    };
    jobs.build-netboot-bundle = {
      # The repo secrets (SSH key for the private secrets input, Cachix)
      # live in the `dev` environment.
      inherit environment;
      permissions = common-permissions;
      steps =
        [
          {
            name = "Checkout repo";
            uses = ghaPins.checkout;
            "with" = {
              fetch-depth = 1;
              persist-credentials = false;
            };
          }
        ]
        ++ common-post-actions
        ++ [
          {
            name = "Build netboot bundle";
            run = ''
              nix -vL build --accept-flake-config .#netboot-bundle --show-trace -o result $LOCAL_OVERRIDES
              # upload-artifact doesn't follow a symlinked store directory
              cp -rL result t1-netboot-bundle
              ls -lh t1-netboot-bundle
            '';
          }
          {
            name = "Upload bundle";
            uses = ghaPins.uploadArtifact;
            "with" = {
              name = "t1-netboot-bundle";
              path = "t1-netboot-bundle";
              retention-days = 14;
              compression-level = 0; # the initrd is already compressed
            };
          }
        ];
    };
  };
}
