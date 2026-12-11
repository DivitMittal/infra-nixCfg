# Eval-only. Confirms the Agent config and the RSSHub manifest carry no
# credentials. Building this check does not build or activate a host.
{
  inputs,
  lib,
  ...
}: {
  perSystem = {
    pkgs,
    system,
    ...
  }: {
    checks = lib.optionalAttrs (system == "x86_64-linux") (let
      fixture = pkgs.writeText "observability-fixture.age" "age-encryption.org/v1\nfixture\n";
      evaluated = inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = {inherit inputs;};
        modules = [
          inputs.agenix.nixosModules.default
          ../modules/hosts/nixos/datadog-agent.nix
          {
            nixpkgs.config.allowUnfree = true;
            system.stateVersion = "26.05";
            networking.hostName = "observability-eval";
            boot.loader.grub.enable = false;
            fileSystems."/" = {
              device = "none";
              fsType = "tmpfs";
            };
            age.identityPaths = ["/run/agenix-identity"];
            homelab.datadog = {
              enable = true;
              openMetrics = true;
              apiKeyAgeFile = fixture;
            };
          }
        ];
      };
      cfg = evaluated.config;
      agent = cfg.services.datadog-agent;
      rsshub = (import ../hosts/nixos/T3/rsshub.nix {}).services.k3s.manifests.rsshub.content;
      # Scan values that can carry secret material.
      rendered = lib.toLower (
        builtins.toJSON {
          extraConfig = agent.extraConfig;
          checks = agent.checks;
          tags = agent.tags;
          rsshub = rsshub;
        }
      );
      forbidden = [
        "api_key"
        "dd_api_key"
        "dsn"
        "zyte.com"
        "replace_before_deploy"
      ];
      leaked = lib.filter (item: lib.hasInfix item rendered) forbidden;
      endpoint = lib.elemAt agent.checks.openmetrics.instances 0;
      containersOf = doc: let
        spec = doc.spec or {};
        template = spec.template or {};
        pod = template.spec or {};
      in
        pod.containers or [];
      report = {
        traceAgentOff = agent.enableTraceAgent == false;
        logsOff = agent.extraConfig.logs_enabled == false;
        tagged = agent.tags == ["env:homelab"];
        federates = lib.hasPrefix "http://MON1.lan:9090/federate?match[]=" endpoint.openmetrics_endpoint;
        # The student grant is a Scrapy Cloud key, not a proxy credential.
        noProxy =
          !lib.any (
            container: lib.any (env: env.name == "PROXY_URI") (container.env or [])
          ) (lib.concatMap containersOf rsshub);
        noSecrets = leaked == [];
      };
      successful = builtins.deepSeq report (lib.all (value: value) (lib.attrValues report));
    in {
      observability-saas = assert lib.assertMsg successful "Observability SaaS evaluation failed: ${builtins.toJSON (report // {inherit leaked;})}";
        pkgs.runCommandNoCC "observability-saas-evaluation" {} "mkdir -p $out";
    });
  };
}
