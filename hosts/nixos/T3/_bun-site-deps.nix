# Fetch the locked packages by content hash so the actual site build is offline.
{
  pkgs,
  pname,
  src,
  lockfile,
  hashes,
}: let
  platform = pkgs.stdenv.hostPlatform;
  os =
    if platform.isDarwin
    then "darwin"
    else "linux";
  cpu =
    if platform.isAarch64
    then "arm64"
    else "x64";

  # Qezta/ui is private, so Bun can't download it inside the sandbox. Fetch the
  # revision the lockfile pins over SSH during evaluation and seed Bun's cache
  # with it, laid out as Bun would have unpacked it.
  uiRev = builtins.substring 0 40 (builtins.elemAt (pkgs.lib.strings.splitString "github:Qezta/ui#" (builtins.readFile lockfile)) 1);
  uiName = "Qezta-ui-${builtins.substring 0 7 uiRev}";
  ui = builtins.fetchGit {
    url = "ssh://git@github.com/Qezta/ui.git";
    ref = "main";
    rev = uiRev;
  };
in
  pkgs.runCommand "${pname}-bun-deps-${platform.system}" {
    nativeBuildInputs = [pkgs.bun pkgs.cacert];
    impureEnvVars = pkgs.lib.fetchers.proxyImpureEnvVars;
    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
    outputHash = hashes.${platform.system};
  } ''
    export HOME="$TMPDIR"
    cp ${src}/package.json package.json
    cp ${lockfile} bun.lock
    export BUN_INSTALL_CACHE_DIR="$TMPDIR/bun-cache"
    uiCache="$BUN_INSTALL_CACHE_DIR/@GH@${uiName}@@@1"
    mkdir -p "$uiCache"
    cp -R ${ui}/. "$uiCache"
    chmod -R u+w "$uiCache"
    printf %s ${uiName} > "$uiCache/.bun-tag"
    bun install --frozen-lockfile --ignore-scripts --linker=hoisted --backend=copyfile \
      --os=${os} --cpu=${cpu}
    # Bun skips git deps whose lock entry lacks an integrity value.
    test -f node_modules/@qezta/ui/package.json
    mv node_modules "$out"
  ''
