{
  ghaPins,
  common-permissions,
  common-actions,
  environment,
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
      inherit environment;
      permissions =
        common-permissions
        // {
          actions = "write";
          pull-requests = "write";
        };
      steps =
        common-actions
        ++ [
          {
            name = "Update generated package sources";
            # nvchecker reads GitHub credentials from a -k keyfile (not GH_TOKEN
            # or ~/.netrc); keep ~/.netrc as well for nix-prefetch-url.
            run = ''
              umask 077
              printf 'machine github.com\nlogin x-access-token\npassword %s\n' "$GH_TOKEN" > "$HOME/.netrc"
              keyfile=$(mktemp)
              trap 'rm -f "$keyfile"' EXIT
              printf '[keys]\ngithub = "%s"\n' "$GH_TOKEN" > "$keyfile"
              nix develop --command pkgs-update -k "$keyfile"
            '';
            env.GH_TOKEN = "\${{ github.token }}";
          }
          {
            name = "Open package update pull request";
            id = "pull-request";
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
          {
            # A pull request opened with the default token starts no workflows;
            # dispatched runs are the exception, and they show up on it because
            # they check its head commit.
            name = "Check the pull request";
            "if" = "steps.pull-request.outputs.pull-request-number != '' && steps.pull-request.outputs.pull-request-operation != 'closed'";
            env = {
              GH_TOKEN = "\${{ github.token }}";
              BRANCH = "\${{ steps.pull-request.outputs.pull-request-branch }}";
            };
            run = ''
              gh workflow run pkgs-sources.yml --repo "$GITHUB_REPOSITORY" --ref "$BRANCH"
              gh workflow run flake-check.yml --repo "$GITHUB_REPOSITORY" --ref "$BRANCH"
            '';
          }
        ];
    };
  };
}
