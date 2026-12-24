{
  pkgs,
  lib,
  config,
  ...
}: let
  # Upstream ghfetch v0.0.19 only accepts --access-token on argv (exposing the
  # PAT via ps and /proc/<pid>/cmdline). Patch cmd/root.go to fall back to
  # reading the token directly from GHFETCH_TOKEN_FILE so the secret never
  # enters argv or environ.
  ghfetchPatched = pkgs.ghfetch.overrideAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + ''
        substituteInPlace cmd/root.go \
          --replace-fail \
            'return errors.New("access token environment variable is not set")' \
            'tokenFile := os.Getenv("GHFETCH_TOKEN_FILE"); if tokenFile == "" { return errors.New("access token not provided: set GHFETCH_TOKEN_FILE or pass --access-token") }; rawToken, err := os.ReadFile(tokenFile); if err != nil { return fmt.Errorf("failed to read GHFETCH_TOKEN_FILE: %w", err) }; accessToken = strings.TrimSpace(string(rawToken)); if accessToken == "" { return fmt.Errorf("GHFETCH_TOKEN_FILE %q is empty", tokenFile) }' \
          --replace-fail \
            '_ = rootCmd.MarkPersistentFlagRequired("access-token")' \
            ""
      '';
  });
in {
  home.packages = lib.attrsets.attrValues {
    # uutils-sed (system sed) breaks on GNU `sed -i 's/..//' file`; pin gnused
    ipfetch = pkgs.symlinkJoin {
      name = "ipfetch";
      paths = [pkgs.ipfetch];
      nativeBuildInputs = [pkgs.makeWrapper];
      postBuild = ''
        wrapProgram $out/bin/ipfetch --prefix PATH : ${lib.makeBinPath [pkgs.gnused]}
      '';
    };
    inherit (pkgs) cpufetch;
    ghfetch = pkgs.writeShellApplication {
      name = "ghfetch";
      text = ''
        export GHFETCH_TOKEN_FILE=${lib.escapeShellArg config.age.secrets."github/general.txt".path}
        exec ${lib.getExe ghfetchPatched} --color magenta --user ${lib.escapeShellArg config.hostSpec.handle} "$@"
      '';
    };
  };
}
