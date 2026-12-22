{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  lanAddress = "192.168.2.3";
  dir = "/var/lib/home-assistant";
  go2rtcDir = "/var/lib/go2rtc-xiaomi";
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
          # Xiaomi camera bridge. v1.11.0 is newer than Home Assistant's bundled
          # go2rtc and carries the cs2+udp keepalive fix for chuangmi.camera.026c05.
          # Host networking is required: the camera handshake times out from
          # Home Assistant's bridged network namespace.
          containers.go2rtc-xiaomi = {
            image = "docker.io/alexxit/go2rtc@sha256:9d36e11da12b098efae2342c50f11e4531874762f4b275151ddb23fe8f3e2a81";
            # go2rtc.yaml is runtime state: go2rtc writes the Xiaomi token to it.
            volumes = ["${go2rtcDir}:/config"];
            extraOptions = ["--network=host" "--cpus=1" "--memory=384m"];
          };
        };
      };
      # RTSP listens on the podman0 address, which exists once Home Assistant runs.
      systemd.services.podman-go2rtc-xiaomi = {
        after = ["podman-home-assistant.service" "network-online.target"];
        wants = ["podman-home-assistant.service" "network-online.target"];
        unitConfig.ConditionPathExists = "${go2rtcDir}/go2rtc.yaml";
        preStart = lib.mkAfter ''
          for _ in $(seq 60); do
            ${pkgs.iproute2}/bin/ip -4 -o addr show dev podman0 2>/dev/null | ${pkgs.gnugrep}/bin/grep -q inet && exit 0
            sleep 1
          done
          echo "podman0 has no IPv4 address" >&2
          exit 1
        '';
      };
      systemd.services.podman-home-assistant = {
        after = ["network-online.target"];
        wants = ["network-online.target"];
      };
      systemd.tmpfiles.rules = [
        "d ${dir} 0700 root root -"
        "d ${go2rtcDir} 0700 root root -"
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
