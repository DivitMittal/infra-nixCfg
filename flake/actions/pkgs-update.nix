{
  ghaPins,
  common-permissions,
  common-actions,
  ...
}: {
  flake.actions-nix.workflows.".github/workflows/pkgs-update.yml" = {
    on = {
      workflow_dispatch = {};
      schedule = [
        {
          cron = "0 0 * * 0"; # Every Sunday at 00:00 UTC, aligned with flake.lock updates
        }
      ];
    };
    jobs.updating-packages = {
      permissions = common-permissions // {pull-requests = "write";};
      steps =
        common-actions
        ++ [
          {
            name = "Update generated package sources";
            run = "nix develop --command pkgs-update";
            env.GH_TOKEN = "\${{ github.token }}";
          }
          {
            name = "Open package update pull request";
            uses = ghaPins.createPullRequest;
            "with" = {
              add-paths = "pkgs/_sources";
              author = "Divit Mittal <64.69.76.69.74.m@gmail.com>";
              committer = "Divit Mittal <64.69.76.69.74.m@gmail.com>";
              commit-message = "chore(pkgs): refresh generated package sources";
              branch = "chore/pkgs-update";
              delete-branch = true;
              title = "chore(pkgs): refresh generated package sources";
              body = "Weekly automated refresh of nvfetcher-generated package sources via `pkgs-update`. This is independent of `flake.lock` updates.";
              draft = true;
            };
          }
        ];
    };
  };
}
