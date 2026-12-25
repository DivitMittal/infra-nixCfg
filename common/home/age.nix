{
  inputs,
  config,
  lib,
  hostPlatform,
  ...
}: let
  secretsPath = inputs.infra-nixCfg-secrets + "/secrets";
  mkSecret = path: {file = secretsPath + "/${path}";};
  agenixDir = "${config.home.homeDirectory}/.ssh/agenix";
in {
  imports = [inputs.ragenix.homeManagerModules.default];

  # Upstream ragenix sets KeepAlive = { Crashed = false; SuccessfulExit = false; }.
  # In launchd.plist(5), `Crashed = false` means "restart on every non-crash exit",
  # which causes activate-agenix to re-decrypt every secret every 10s forever
  # (generation passed 2.2M on L1). Keep only `SuccessfulExit = false` so it
  # runs once per load and retries only on failure.
  launchd.agents.activate-agenix.config.KeepAlive = lib.mkIf hostPlatform.isDarwin (lib.mkForce {
    SuccessfulExit = false;
  });

  ## Post-quantum: `id_mlkem` is a hybrid ML-KEM-768 + X25519 age identity
  ## (`age-keygen -pq`, age >= 1.3), recipient `age1pq1...`. Secrets encrypted
  ## to it stay confidential against "harvest now, decrypt later". The
  ## ed25519 SSH identity is kept as a fallback so files not yet rekeyed in
  ## infra-nixCfg-secrets still decrypt; agenix skips unreadable identities.
  age.identityPaths = [
    "${agenixDir}/id_mlkem"
    "${agenixDir}/id_ed25519"
  ];
  age.secretsDir = "${config.xdg.configHome}/agenix";

  age.secrets = {
    "github/general.txt" = mkSecret "forge/github/general.age";
    "weechat/sec.conf" = mkSecret "comms/weechat.sec.conf.age";
    "nix.conf" = mkSecret "nix/nix.conf.age";
    "id_passage" = mkSecret "passage.age";
    "google/client_id.age" = mkSecret "comms/email/client_id.age";
    "google/client_secret.age" = mkSecret "comms/email/client_secret.age";
    "ai/openrouter.age" = mkSecret "ai/openrouter.age";
    ## Shared credential store read by nvchecker/nvfetcher (Python's netrc
    ## ignores $NETRC, so it must live at ~/.netrc), git (via libcurl), wget,
    ## aria2, yt-dlp `--netrc` and Python requests. Add hosts with
    ## `agenix -e netrc.age` in infra-nixCfg-secrets; agenix's default 0400
    ## mode satisfies Python's "no group/other access" check.
    "netrc" =
      mkSecret "netrc.age"
      // {path = "${config.home.homeDirectory}/.netrc";};
  };
}
