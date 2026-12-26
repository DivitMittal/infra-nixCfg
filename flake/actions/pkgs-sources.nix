{
  common-permissions,
  common-actions,
  environment,
  ...
}: {
  # Downloads every source in pkgs/_sources, which evaluating alone never does.
  # Only for changes to those files: it pulls all platforms' release binaries.
  flake.actions-nix.workflows.".github/workflows/pkgs-sources.yml" = {
    on = {
      pull_request = {
        branches = ["master"];
        paths = ["pkgs/_sources/**" "flake/packages/pkgs-sources.nix"];
      };
      # pkgs-update dispatches this on the branch it opens.
      workflow_dispatch = {};
    };
    jobs.downloading-sources = {
      permissions = common-permissions;
      inherit environment;
      steps =
        common-actions
        ++ [
          {
            name = "Download package sources";
            run = "nix build --accept-flake-config --keep-going --no-link --print-build-logs .#pkgs-sources $LOCAL_OVERRIDES";
          }
        ];
    };
  };
}
