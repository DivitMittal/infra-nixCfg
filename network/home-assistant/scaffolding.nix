# Opt-in scaffolding for devices and entities added after initial Home Assistant
# onboarding. Variables default to empty maps so `tofu plan` succeeds on a fresh
# instance while every resource block stays schema-validated by `tofu validate`.
#
# Populate via a private tfvars file or TF_VAR_* after assigning static DHCP
# leases on R1 (hosts/openwrt/R1) and discovering entity IDs in Home Assistant:
#
# 1. WLED + DHT11 desk light & environmental sensors:
#    wled_hosts = {
#      desk = { host = "192.168.2.50" }
#    }
#    desk_temperature_entity_id = "sensor.wled_desk_temperature"
#    desk_humidity_entity_id    = "sensor.wled_desk_humidity"
#    entity_assignments = {
#      "light.wled_desk" = {
#        area_key = "desk"
#        name     = "Desk LED Strip"
#        icon     = "mdi:led-strip-variant"
#        labels   = ["lighting"]
#      }
#      "sensor.wled_desk_temperature" = {
#        area_key = "desk"
#        labels   = ["sensors"]
#      }
#      "sensor.wled_desk_humidity" = {
#        area_key = "desk"
#        labels   = ["sensors"]
#      }
#    }
#
# 2. Xiaomi Air Purifier (via ha_xiaomi_home, declaratively mounted on T1 with
#    zero re-pairing via Mi Home OAuth login — region `i2` for India; redirect
#    URL is `http://homeassistant.local:8123` — or built-in local xiaomi_miio
#    with the extracted device token; assign static DHCP lease on R1):
#    entity_assignments = {
#      "fan.xiaomi_air_purifier" = {
#        area_key = "living_room"
#        name     = "Air Purifier"
#        icon     = "mdi:air-purifier"
#        labels   = ["air_quality"]
#      }
#      "sensor.xiaomi_air_purifier_pm25" = {
#        area_key = "living_room"
#        labels   = ["air_quality", "sensors"]
#      }
#    }
#
# 3. Xiaomi Mi Home Camera (static DHCP lease on R1; ha_xiaomi_home v0.5.0 has
#    no camera.py platform for video streams, so it only exposes supported MIoT
#    controls/sensors/events — use local RTSP/ONVIF for live camera feeds):
#    entity_assignments = {
#      "camera.xiaomi_living_room" = {
#        area_key = "living_room"
#        name     = "Living Room Camera"
#        icon     = "mdi:cctv"
#        labels   = ["cameras"]
#      }
#    }
#
# 4. CP Plus ezyKam+ (local ONVIF/RTSP integration):
#    entity_assignments = {
#      "camera.cpplus_entry" = {
#        area_key = "home"
#        name     = "Entry Camera"
#        icon     = "mdi:cctv"
#        labels   = ["cameras"]
#      }
#    }
#
# 5. Smart Life / Tuya Wi-Fi bulbs (via tuya_local, declaratively mounted on T1;
#    zero device reset/re-pairing via Smart Life app QR login in Tuya Local,
#    with static DHCP leases on R1; manages homeassistant_entity_settings +
#    additive homeassistant_entity_label resources):
#    entity_assignments = {
#      "light.living_room_bulb" = {
#        area_key = "living_room"
#        name     = "Living Room Bulb"
#        icon     = "mdi:lightbulb"
#        labels   = ["lighting"]
#      }
#      "light.desk_bulb" = {
#        area_key = "desk"
#        name     = "Desk Bulb"
#        icon     = "mdi:lightbulb"
#        labels   = ["lighting"]
#      }
#    }
_: {
  variable = {
    wled_hosts = {
      type = "map(object({ host = string }))";
      default = {};
      description = "Map of WLED controller keys to static LAN hosts/IPs to register via the wled config flow.";
    };
    entity_assignments = {
      type = "map(object({ area_key = optional(string), name = optional(string), icon = optional(string), labels = optional(set(string), []) }))";
      default = {};
      description = "Map of Home Assistant entity_id to area_key (desk|living_room|home|study|stairs), optional display name/icon, and additive label keys.";
    };
  };

  locals = {
    area_id_by_key = {
      desk = "\${homeassistant_area.desk.id}";
      living_room = "\${homeassistant_area.living_room.id}";
      home = "\${homeassistant_area.home.id}";
      study = "\${homeassistant_area.study.id}";
      stairs = "\${homeassistant_area.stairs.id}";
    };
    label_id_by_key = {
      managed_by_tofu = "\${homeassistant_label.managed_by_tofu.id}";
      lighting = "\${homeassistant_label.lighting.id}";
      sensors = "\${homeassistant_label.sensors.id}";
      air_quality = "\${homeassistant_label.air_quality.id}";
      cameras = "\${homeassistant_label.cameras.id}";
    };
    entity_label_pairs = "\${merge([for entity_id, cfg in var.entity_assignments : { for label_key in cfg.labels : \"\${entity_id}/\${label_key}\" => { entity_id = entity_id, label_id = local.label_id_by_key[label_key] } }]...)}";
  };

  resource = {
    homeassistant_integration.wled = {
      for_each = "\${var.wled_hosts}";
      domain = "wled";
      steps = {
        user = {
          host = "\${each.value.host}";
        };
      };
    };

    homeassistant_entity_settings.managed = {
      for_each = "\${var.entity_assignments}";
      entity_id = "\${each.key}";
      area_id = "\${each.value.area_key != null ? local.area_id_by_key[each.value.area_key] : null}";
      name = "\${each.value.name}";
      icon = "\${each.value.icon}";
    };

    # Use homeassistant_entity_label rather than entity_settings.labels so
    # labels added in the UI are preserved instead of overwritten.
    homeassistant_entity_label.managed = {
      for_each = "\${local.entity_label_pairs}";
      entity_id = "\${each.value.entity_id}";
      label_id = "\${each.value.label_id}";
      depends_on = ["homeassistant_entity_settings.managed"];
    };
  };
}
