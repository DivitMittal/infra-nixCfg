# GitHub Actions used across DivitMittal and Qezta workflows, pinned by commit
# SHA with the release tag beside each. Bump a pin here, then run
# `nix flake update infra-nixCfg` and `nix run .#render-workflows` in each
# consuming repo. In actions.nix modules: `uses = ghaPins.checkout;`.
{
  checkout = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"; # v7.0.1
  nixQuickInstall = "nixbuild/nix-quick-install-action@e0ea8f6061c766e5c1d927cea8be769a1c5108a9"; # v36
  magicNixCache = "DeterminateSystems/magic-nix-cache-action@84c0677f58dcedf3b91f8223ce36a9ea5b3c84b7"; # v15
  updateFlakeLock = "DeterminateSystems/update-flake-lock@da03c0f078bc4b2c37ee4f7e072d34bf8f188bb3"; # v29
  nixInstaller = "DeterminateSystems/nix-installer-action@3138316df39ed29be04236d7ffc686fa525866aa"; # v23
  flakehubPush = "DeterminateSystems/flakehub-push@e001ee821cdb763ef120c01f1048bfb2f938bb9c"; # v7
  tailscale = "tailscale/github-action@064b10558093f38325e838ddea35486bdc6b1d5c"; # v4.4.0
  createPullRequest = "peter-evans/create-pull-request@3ffccacd46053766916f087ce41d627c0b8cf2d1"; # v8.1.3
  gitAutoCommit = "stefanzweifel/git-auto-commit-action@ba8f12b1ba51822476f48735ae8e6308bd9f8be6"; # v7.3.1
  uploadArtifact = "actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9"; # v7.0.2
  cache = "actions/cache@55cc8345863c7cc4c66a329aec7e433d2d1c52a9"; # v6.1.0
  cachix = "cachix/cachix-action@982fc1dcbd6f7b2fc2fffb14df5755bd482f4a1d"; # v18.0.0
  sshAgent = "webfactory/ssh-agent@e83874834305fe9a4a2997156cb26c5de65a8555"; # v0.10.0
  setupUv = "astral-sh/setup-uv@36300bab3f61b84e19f32b6bd26b7897f3c7e951"; # v10.4.2
  releasePlease = "googleapis/release-please-action@668c1de704f17c706ec89857d41bc761a4835d9a"; # v5.0.2
}
