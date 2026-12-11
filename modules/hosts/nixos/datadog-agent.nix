# Datadog Agent for the one-year grant. The API key stays in an age file.
# Check configuration is rendered into the Nix store, so it must stay public:
# no private-location credentials, no DSNs, and no log pipelines.
{
  config,
  inputs,
  lib,
  ...
}: let
  cfg = config.homelab.datadog;
  federateNames = [
    "probe_success"
    "probe_duration_seconds"
    "up"
    "node_memory_MemAvailable_bytes"
    "node_memory_MemTotal_bytes"
    "node_filesystem_avail_bytes"
    "node_filesystem_size_bytes"
    "node_load1"
    "ifHCInOctets"
    "ifHCOutOctets"
    "ifInErrors"
    "ifOutErrors"
  ];
  federateMatch = ''{__name__=~"${lib.concatStringsSep "|" federateNames}"}'';
  # /metrics on Prometheus is its own process, not the series it scrapes.
  openmetricsEndpoint = "http://MON1.lan:9090/federate?match[]=${lib.escapeURL federateMatch}";
in {
  options.homelab.datadog = {
    enable = lib.mkEnableOption "Datadog Agent";
    openMetrics = lib.mkEnableOption "federate MON1's Prometheus into Datadog";
    apiKeyAgeFile = lib.mkOption {
      type = lib.types.path;
      description = "Age file containing one Datadog API key line.";
      default = inputs.infra-nixCfg-secrets + "/secrets/homelab/datadog-api-key.age";
      defaultText = "infra-nixCfg-secrets/secrets/homelab/datadog-api-key.age";
    };
    site = lib.mkOption {
      type = lib.types.str;
      default = "datadoghq.com";
      description = "Must match the grant: datadoghq.com, datadoghq.eu, us3.datadoghq.com, or us5.datadoghq.com.";
    };
  };

  config = lib.mkIf cfg.enable {
    age.secrets.datadog-api-key = {
      file = cfg.apiKeyAgeFile;
      owner = "datadog";
      group = "datadog";
      mode = "0400";
    };

    services.datadog-agent = {
      enable = true;
      apiKeyFile = config.age.secrets.datadog-api-key.path;
      inherit (cfg) site;
      tags = ["env:homelab"];
      enableLiveProcessCollection = true;
      enableTraceAgent = false;
      extraConfig = {
        logs_enabled = false;
      };
      checks = lib.mkIf cfg.openMetrics {
        openmetrics = {
          init_config = {};
          instances = [
            {
              openmetrics_endpoint = openmetricsEndpoint;
              namespace = "homelab";
              metrics = federateNames;
              min_collection_interval = 60;
            }
          ];
        };
      };
    };
  };
}
