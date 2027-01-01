{
  ghaPins,
  attic-push,
  common-permissions,
  common-actions,
  environment,
  ...
}: {
  flake.actions-nix.workflows.".github/workflows/home-build.yml" = {
    on = {
      push.tags = ["home*"];
    };
    jobs.build-home-manager-and-graph = {
      runs-on = "macos-15-intel";
      # L1 (x86_64-darwin) starts cold every run: ~2k derivations from source
      # and ~6.5 GiB of downloads. Tag runs can't read each other's Actions
      # cache, Cachix is pull-only and Darwin closures don't go to attic, so
      # nothing carries over. 360 is the GitHub-hosted maximum.
      timeout-minutes = 360;
      permissions = common-permissions // {contents = "read";};
      inherit environment;
      steps =
        common-actions
        ++ [
          {
            name = "Builds a home-manager configuration";
            # --keep-going: a dead cask URL fails the run either way, but the
            # rest still builds and every broken cask shows up in one run.
            run = "nix build --accept-flake-config --option fallback true --keep-going .#homeConfigurations.L1.activationPackage --show-trace $LOCAL_OVERRIDES";
          }
          attic-push
          {
            name = "Generate home-manager dependency graph";
            run = "nix -vL run github:craigmbooth/nix-visualize -- --verbose --output ./home_graph.png ./result";
          }
          {
            # The full-size PNG is ~30 MB; labels stay readable at half size.
            name = "Invert graph colors and shrink";
            run = "nix run nixpkgs#imagemagick -- home_graph.png -channel RGB -negate +channel -resize 50% -quality 80 home_graph.webp";
          }
          {
            name = "Hand the graph to publish-graph";
            uses = ghaPins.uploadArtifact;
            "with" = {
              name = "home-graph";
              path = "home_graph.webp";
              retention-days = 1;
            };
          }
        ];
    };
    # The README loads the graph from the home-graph branch, which holds one
    # commit with the newest copy, so renders don't pile up in history. Pushes
    # made with GITHUB_TOKEN start no workflows.
    jobs.publish-graph = {
      needs = ["build-home-manager-and-graph"];
      runs-on = "ubuntu-latest";
      timeout-minutes = 5;
      permissions = {
        actions = "read";
        contents = "write";
      };
      steps = [
        {
          name = "Replace the home-graph branch";
          env.GH_TOKEN = "\${{ github.token }}";
          run = ''
            gh run download "$GITHUB_RUN_ID" --repo "$GITHUB_REPOSITORY" --name home-graph --dir graph
            cd graph
            git init -q
            git config user.name "GitHub Actions Bot"
            git config user.email bot@github.com
            git add home_graph.webp
            git commit -q -m "home graph of ''${GITHUB_SHA::8}"
            gh auth setup-git
            git push --force "$GITHUB_SERVER_URL/$GITHUB_REPOSITORY.git" HEAD:refs/heads/home-graph
          '';
        }
      ];
    };
  };
}
