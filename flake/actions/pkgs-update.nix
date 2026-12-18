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
      permissions = common-permissions // {pull-requests = "write";};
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
