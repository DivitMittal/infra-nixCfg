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
    # Listed one by one instead of default_config, which also starts the recorder,
    # history, energy, voice, cloud, Bluetooth and network discovery. T1 is the
    # router, so Home Assistant runs only what is used.
    config:
    homeassistant:
      latitude: !secret home_latitude
      longitude: !secret home_longitude
    frontend:
      themes: !include_dir_merge_named themes
      extra_module_url:
        - /local/e1-panel.js?v=${builtins.hashFile "md5" ./e1-panel.js}
    go2rtc:
    mobile_app:
    person:
    stream:
    logger:
      default: warning
    # WLED's DHT11 temperature is only in its JSON API, not in MQTT.
    rest:
      - resource: http://192.168.50.99/json/info
        scan_interval: 60
        sensor:
          - name: Desk Temperature
            unique_id: wled_desk_dht11_temperature
            value_template: "{{ value_json.wled_assitant.dht11.temp_c }}"
            availability: "{{ value_json.wled_assitant.dht11.status == 'ok' }}"
            device_class: temperature
            state_class: measurement
            unit_of_measurement: "°C"
    lovelace:
      dashboards:
        e1-panel:
          mode: yaml
          title: E1
          icon: mdi:tablet-dashboard
          filename: e1-panel.yaml
    automation: !include automations.yaml
    script: !include scripts.yaml
    scene: !include scenes.yaml
  '';
  # Full-screen view for E1 (Echo Show 5). JSON is valid YAML. Entities that do
  # not exist yet stay hidden, so planned devices can be listed up front.
  e1Dashboard = pkgs.writeText "e1-panel.yaml" (builtins.toJSON {
    title = "E1";
    views = [
      {
        title = "E1";
        path = "home";
        type = "panel";
        cards = [
          {
            type = "custom:e1-panel";
            lights = [
              {
                entity = "light.study_bulb";
                name = "Study";
                icon = "mdi:desk-lamp";
              }
              {
                entity = "light.bedroom_bulb";
                name = "Bedroom";
                icon = "mdi:bed";
              }
              {
                entity = "light.desk_ambient_light";
                name = "Desk";
                icon = "mdi:led-strip-variant";
              }
            ];
            cameras = [
              {
                entity = "camera.first_floor_stairs";
                name = "Stairs 1";
                icon = "mdi:cctv";
              }
              {
                entity = "camera.second_floor_stairs";
                name = "Stairs 2";
                icon = "mdi:cctv";
              }
              {
                entity = "camera.balcony";
                name = "Balcony";
                icon = "mdi:cctv";
              }
              {
                entity = "camera.dining";
                name = "Dining";
                icon = "mdi:cctv";
              }
              {
                entity = "camera.bedroom";
                name = "Bedroom";
                icon = "mdi:cctv";
              }
              {
                entity = "camera.kitchen";
                name = "Kitchen";
                icon = "mdi:cctv";
              }
            ];
            sensors = [
              {
                entity = "sensor.air_purifier_pm2_5";
                name = "PM2.5 µg/m³";
                unit = "";
                always = true;
              }
              {
                entity = "sensor.desk_temperature";
                name = "Temperature";
              }
              {
                entity = "sensor.desk_ambient_light_humidity";
                name = "Humidity";
              }
            ];
          }
        ];
      }
    ];
  });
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
      age.secrets =
        lib.genAttrs credentials (name: {file = secret name;})
        // {
          "home-assistant-secrets.yaml".file = secret "home-assistant-secrets.yaml";
          "go2rtc-xiaomi.yaml".file = secret "go2rtc-xiaomi.yaml";
        };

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
              "${config.age.secrets."home-assistant-secrets.yaml".path}:/config/secrets.yaml:ro"
              "${e1Dashboard}:/config/e1-panel.yaml:ro"
              "${./e1-panel.js}:/config/www/e1-panel.js:ro"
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
            # A missing file is seeded from the encrypted copy.
            volumes = ["${go2rtcDir}:/config"];
            extraOptions = ["--network=host" "--cpus=1" "--memory=384m"];
          };
        };
      };
      # RTSP listens on the podman0 address, which exists once Home Assistant runs.
      systemd.services.podman-go2rtc-xiaomi = {
        after = ["podman-home-assistant.service" "network-online.target"];
        wants = ["podman-home-assistant.service" "network-online.target"];
        preStart = lib.mkAfter ''
          [ -s ${go2rtcDir}/go2rtc.yaml ] || install -m 0600 ${config.age.secrets."go2rtc-xiaomi.yaml".path} ${go2rtcDir}/go2rtc.yaml
          for _ in $(seq 60); do
            ${pkgs.iproute2}/bin/ip -4 -o addr show dev podman0 2>/dev/null | ${pkgs.gnugrep}/bin/grep -q inet && exit 0
            sleep 1
          done
          echo "podman0 has no IPv4 address" >&2
          exit 1
        '';
      };
      systemd.services.podman-home-assistant = {
        restartTriggers = [(secret "home-assistant-secrets.yaml")];
        after = ["network-online.target"];
        wants = ["network-online.target"];
      };

      services.avahi = {
        # Keep reflector off: reflecting across lan-host and r1ap0 bounced
        # L1's own mDNS records back onto the LAN, triggering macOS Bonjour
        # name conflicts (L1 -> L1 (2) -> L1 (3), LocalHostName L1-2).
        # T1 still serves its own avahi-publish names on both interfaces.
        settings.reflector.enable-reflector = false;
        settings.server.allow-interfaces = ["lan-host" "r1ap0"];
        extraServiceFiles.home-assistant = ''
          <?xml version="1.0" standalone="no"?>
          <!DOCTYPE service-group SYSTEM "avahi-service.dtd">
          <service-group>
            <name>Home</name>
            <service>
              <type>_home-assistant._tcp</type>
              <host-name>homeassistant.local</host-name>
              <port>8123</port>
              <txt-record>location_name=Home</txt-record>
              <txt-record>base_url=http://${lanAddress}:8123</txt-record>
              <txt-record>internal_url=http://${lanAddress}:8123</txt-record>
              <txt-record>version=2026.11.2</txt-record>
              <txt-record>requires_api_password=True</txt-record>
            </service>
          </service-group>
        '';
      };
      systemd.tmpfiles.rules = [
        "d ${dir} 0700 root root -"
        "d ${go2rtcDir} 0700 root root -"
        "d ${dir}/custom_components 0700 root root -"
        "d ${dir}/www 0755 root root -"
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

      # Home Assistant (8123) is scraped by MON1 and used by LAN/E1 clients;
      # Mosquitto (1883) receives WLED telemetry from r1ap0 and LAN clients.
      # Trust podman0 so the bridged HA container can reach host-network go2rtc.
      networking.firewall = {
        interfaces.${"lan-host"}.allowedTCPPorts = [8123 1883];
        interfaces.r1ap0.allowedTCPPorts = [8123 1883];
        trustedInterfaces = ["podman0"];
      };
    })
    (lib.mkIf enabled {
      # T1 announces .local names for devices that cannot do it themselves. The
      # Home Assistant container is bridged, so its own mDNS never reaches the
      # LAN. R0, R1 and S1 have no mDNS responder.
      systemd.services = lib.mapAttrs' (name: address:
        lib.nameValuePair "mdns-${lib.toLower name}" {
          description = "Announce ${name}.local on the LAN";
          after = ["avahi-daemon.service" "network-online.target"];
          wants = ["network-online.target"];
          bindsTo = ["avahi-daemon.service"];
          wantedBy = ["multi-user.target"];
          serviceConfig = {
            ExecStart = "${pkgs.avahi}/bin/avahi-publish -a -R ${name}.local ${address}";
            Restart = "always";
            RestartSec = 5;
            DynamicUser = true;
          };
        }) {
        homeassistant = lanAddress;
        R0 = "192.168.1.1";
        R1 = "192.168.2.1";
        S1 = "192.168.2.2";
      };
    })
  ];
}
