{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  lanAddress = "192.168.2.3";
  dir = "/var/lib/home-assistant";
  secret = name: inputs.infra-nixCfg-secrets + "/secrets/homelab/${name}.age";
  credentials = ["mqtt-home-assistant" "mqtt-wled-desk"];
  enabled = lib.all (name: builtins.pathExists (secret name)) credentials;
  tuyaLocal = pkgs.fetchFromGitHub {
    owner = "make-all";
    repo = "tuya-local";
    tag = "2026.12.0";
    hash = "sha256-wvZFAoZtCWfIHI9uMy+pj44j9ZVbWtynAOMCFQEWSq0=";
  };
  xiaomiHome = pkgs.fetchFromGitHub {
    owner = "XiaoMi";
    repo = "ha_xiaomi_home";
    tag = "v0.5.0";
    hash = "sha256-m6Az3HN/MfhCrB+QZfDtoBW+lnmPYQsrlAGrF72q7fU=";
  };
  configuration = pkgs.writeText "home-assistant.yaml" ''
    default_config:
    automation: !include automations.yaml
    script: !include scripts.yaml
    scene: !include scenes.yaml
  '';
in {
  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = enabled || !(lib.any (name: builtins.pathExists (secret name)) credentials);
          message = "T1 Home Assistant requires both encrypted MQTT credential files.";
        }
      ];
    }
    (lib.mkIf enabled {
      age.secrets = lib.genAttrs credentials (name: {file = secret name;});

      virtualisation = {
        podman.enable = true;
        oci-containers = {
          backend = "podman";
          containers.home-assistant = {
            # Home Assistant 2026.11.2 (compatible with E1's Companion 2026.11.1).
            image = "ghcr.io/home-assistant/home-assistant@sha256:493a07e8f6530fc640223f4a0a5248f20a61ca2f718bb1d31efbf08a2c5ea28f";
            volumes = [
              "${dir}:/config"
              "${configuration}:/config/configuration.yaml:ro"
              "${tuyaLocal}/custom_components/tuya_local:/config/custom_components/tuya_local:ro"
              "${xiaomiHome}/custom_components/xiaomi_home:/config/custom_components/xiaomi_home:ro"
            ];
            # Enforce the dashboard's bind address at the container boundary.
            # Home Assistant migrates HTTP YAML to UI-managed settings.
            ports = ["${lanAddress}:8123:8123"];
            extraOptions = ["--cpus=1" "--memory=2g"];
            environment.TZ = "Asia/Kolkata";
          };
        };
      };
      systemd.services.podman-home-assistant = {
        after = ["network-online.target"];
        wants = ["network-online.target"];
      };
      systemd.tmpfiles.rules = [
        "d ${dir} 0700 root root -"
        "d ${dir}/custom_components 0700 root root -"
        "f ${dir}/automations.yaml 0600 root root - []"
        "f ${dir}/scripts.yaml 0600 root root - {}"
        "f ${dir}/scenes.yaml 0600 root root - []"
      ];

      services.mosquitto = {
        enable = true;
        persistence = true;
        listeners = [
          {
            address = lanAddress;
            settings.allow_anonymous = false;
            users = {
              home-assistant = {
                passwordFile = config.age.secrets.mqtt-home-assistant.path; # ggignore: runtime path, not a password
                acl = [
                  "read homeassistant/#"
                  "write homeassistant/status"
                  "readwrite wled/desk/#"
                ];
              };
              wled-desk = {
                passwordFile = config.age.secrets.mqtt-wled-desk.path; # ggignore: runtime path, not a password
                acl = [
                  "readwrite wled/desk/#"
                  "read homeassistant/status"
                  "write homeassistant/sensor/+/#"
                  "write homeassistant/+/+/config"
                  "write homeassistant/+/+/+/config"
                ];
              };
            };
          }
        ];
      };
      systemd.services.mosquitto = {
        after = ["network-online.target"];
        wants = ["network-online.target"];
      };
    })
  ];
}
