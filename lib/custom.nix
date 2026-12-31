{lib, ...}: {
  # GitHub Actions pinned by SHA, for actions.nix workflow definitions.
  ghaPins = import ./gha-pins.nix;

  # Re-evaluate a flake input's outputs with some of its inputs swapped, e.g.
  # `withFlakeInputs inputs.yazi {nixpkgs = inputs.nixpkgs-2605;}`. Lets Intel
  # Macs (x86_64-darwin, dropped by nixpkgs 26.11) keep using inputs that
  # otherwise follow unstable nixpkgs.
  withFlakeInputs = flake: overrides: let
    outputs = (import "${flake}/flake.nix").outputs (flake.inputs // overrides // {self = result;});
    result = flake // outputs;
  in
    result;

  # The installable must be a string, not a derivation: only the launcher is
  # retained by the profile. nix run fetches/builds the target on first use.
  mkNixRunBin = pkgs: name: installable:
    pkgs.writeShellScriptBin name ''
      exec nix run ${lib.escapeShellArg installable} -- "$@"
    '';

  # Packages a pinned release binary from an Aqua-generated manifest (see lib/README.md).
  mkAquaBin = pkgs: manifest: (import ./aqua.nix {inherit pkgs;}).mkAquaBin manifest;

  # Creates a lightweight macOS .app stub (plus optional CLI shims) that realizes
  # a pinned Nix package on first launch without retaining its closure.
  mkDeferredDarwinApp = pkgs: args: (import ./deferred-darwin-app.nix {inherit pkgs;}).mkDeferredDarwinApp args;

  # Creates a lightweight macOS CLI wrapper derivation (`meta.mainProgram` set)
  # that realizes a pinned Nix package on first run without retaining its closure.
  mkDeferredDarwinBin = pkgs: args: (import ./deferred-darwin-app.nix {inherit pkgs;}).mkDeferredDarwinBin args;

  # Creates a $out/bin/<formula> that runs a Homebrew formula ephemerally via zerobrew.
  # Darwin-only: pkgs.customDarwin must be present.
  mkZbxBin = pkgs: formula:
    pkgs.writeShellScriptBin formula ''
      exec ${pkgs.customDarwin.zerobrew-bin}/bin/zbx ${formula} "$@"
    '';

  # Creates a $out/bin/<name> that ephemerally runs a Python tool via `uv tool run`.
  # Equivalent to `uvx <args>`. Uses pkgs.uv from nixpkgs.
  mkUvxBin = pkgs: name: args:
    pkgs.writeShellScriptBin name ''
      exec ${pkgs.uv}/bin/uv tool run ${args} "$@"
    '';

  # APM (microsoft/apm) from PyPI via uv; the same derivation as
  # `mkUvxBin pkgs "apm" "--from apm-cli apm"`.
  mkApmBin = pkgs:
    pkgs.writeShellScriptBin "apm" ''
      exec ${pkgs.uv}/bin/uv tool run --from apm-cli apm "$@"
    '';

  # Devshell startup snippet: `startup.apm-init.text = customLib.mkApmInit pkgs apm;`
  # In a project with an apm.yml it runs `apm install` + `apm compile`, so the
  # agent context (AGENTS.md, CLAUDE.md, .claude/rules, MCP configs, ...) is in
  # place as soon as the shell loads. It reruns only when apm.yml, the lockfile,
  # .apm/ or the apm launcher change, or AGENTS.md/CLAUDE.md go missing, so
  # re-entry costs a few hashes and no network. Failures warn, never break the
  # shell. APM_INIT=0 skips it. State lives in .direnv/ (else ~/.cache/apm-init).
  mkApmInit = pkgs: apm: let
    sha = "${pkgs.coreutils}/bin/sha256sum";
  in ''
    if [ "''${APM_INIT:-1}" != 0 ] && [ -f "''${PRJ_ROOT:-$PWD}/apm.yml" ]; then
      (
        cd "''${PRJ_ROOT:-$PWD}" || exit 0
        if [ -d .direnv ]; then
          state=.direnv
        else
          state="''${XDG_CACHE_HOME:-$HOME/.cache}/apm-init/$(pwd | ${sha} | cut -c1-16)"
        fi
        mkdir -p "$state" 2>/dev/null || exit 0
        stamp() {
          {
            echo ${apm}
            cat apm.yml apm.lock.yaml 2>/dev/null
            [ -d .apm ] && ${pkgs.findutils}/bin/find .apm -type f -exec ${sha} {} + | LC_ALL=C sort
            ls -d AGENTS.md CLAUDE.md 2>/dev/null
          } | ${sha} | cut -d' ' -f1
        }
        [ "$(stamp)" = "$(cat "$state/apm-init.stamp" 2>/dev/null)" ] && exit 0
        echo "apm-init: apm install && apm compile" >&2
        if ${apm}/bin/apm install >"$state/apm-init.log" 2>&1 &&
          ${apm}/bin/apm compile >>"$state/apm-init.log" 2>&1; then
          stamp >"$state/apm-init.stamp"
        else
          echo "apm-init: failed, see $state/apm-init.log (APM_INIT=0 skips)" >&2
        fi
      )
    fi
  '';

  # Runs an npm CLI on demand. Keep Node available for executables that use
  # a Node shebang rather than forcing them to run under Bun.
  mkBunxBin = pkgs: name: pkg:
    pkgs.writeShellScriptBin name ''
      export PATH=${lib.makeBinPath [pkgs.nodejs]}:"$PATH"
      exec ${pkgs.bun}/bin/bunx --package ${lib.escapeShellArg pkg} ${lib.escapeShellArg name} "$@"
    '';

  ## Intro: Scans a directory and returns a list of paths to all Nix modules (directories or .nix files)
  ## excluding the default.nix file in the scanned directory itself.
  ## Performance note: This function calls builtins.readDir which is evaluated at parse time.
  ## The results are effectively memoized per unique path by Nix's evaluation caching,
  ## so multiple calls with the same path don't re-read the directory.
  ## Returns: List of absolute paths like [ /path/to/dir/module1.nix /path/to/dir/subdir ]
  ## Replaced by inputs.import-tree — see github:vic/import-tree
  scanPaths = _path: let
    entries = builtins.readDir _path;
    filteredEntries =
      lib.attrsets.filterAttrs (
        name: type:
          (type == "directory") || ((name != "default.nix") && (lib.strings.hasSuffix ".nix" name))
      )
      entries;
  in
    lib.lists.map (name: _path + "/${name}") (lib.attrsets.attrNames filteredEntries);
}
