{
  ghaPins,
  common-actions,
  environment,
  ...
}: {
  # Regenerates the OpenWrt package locks with their signatures checked and
  # builds the images from them, for hosts that can't run
  # `nix run .#openwrt-lock` (it needs x86_64-linux).
  # Commits nothing: the new locks are an artifact, and the log shows the diff.
  flake.actions-nix.workflows.".github/workflows/openwrt-lock.yml" = {
    on = {
      pull_request = {
        branches = ["master"];
        paths = [
          "flake/network/openwrt/_lock.nix"
          "flake/network/openwrt/openwrt-images.nix"
          "flake/actions/openwrt-lock.nix"
        ];
      };
      workflow_dispatch = {};
    };
    jobs.locking-openwrt = {
      permissions.contents = "read";
      inherit environment;
      timeout-minutes = 30;
      steps =
        common-actions
        ++ [
          {
            name = "Lock the OpenWrt package lists";
            run = ''
              nix run $LOCAL_OVERRIDES .#openwrt-lock
              git add --intent-to-add flake/network/openwrt
              git diff -- flake/network/openwrt
            '';
          }
          {
            name = "Build both router images from the new locks";
            run = "nix build --no-link --print-build-logs --accept-flake-config $LOCAL_OVERRIDES .#openwrt-r1-router .#immortalwrt-r1-router";
          }
          {
            name = "Keep the new locks";
            uses = ghaPins.uploadArtifact;
            "with" = {
              name = "openwrt-locks";
              path = "flake/network/openwrt/*.lock.json";
            };
          }
        ];
    };
  };
}
