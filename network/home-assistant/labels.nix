# Baseline Home Assistant labels for grouping devices and entities across areas.
_: {
  resource.homeassistant_label = {
    managed_by_tofu = {
      id = "managed_by_tofu";
      name = "Managed by OpenTofu";
      icon = "mdi:terraform";
      color = "indigo";
      description = "Resources declared in infra-nixCfg";
    };
    lighting = {
      id = "lighting";
      name = "Lighting";
      icon = "mdi:lightbulb-group";
      color = "amber";
      description = "Lights and addressable LED strips (e.g. WLED)";
    };
    sensors = {
      id = "sensors";
      name = "Sensors";
      icon = "mdi:thermometer";
      color = "teal";
      description = "Environmental and telemetry sensors (e.g. DHT11)";
    };
    air_quality = {
      id = "air_quality";
      name = "Air Quality";
      icon = "mdi:air-purifier";
      color = "cyan";
      description = "Air purifiers and particulate/VOC monitors";
    };
    cameras = {
      id = "cameras";
      name = "Cameras";
      icon = "mdi:cctv";
      color = "red";
      description = "Local ONVIF/RTSP and IP cameras";
    };
  };

  output.label_ids = {
    description = "Declared Home Assistant label IDs.";
    value = {
      managed_by_tofu = "\${homeassistant_label.managed_by_tofu.id}";
      lighting = "\${homeassistant_label.lighting.id}";
      sensors = "\${homeassistant_label.sensors.id}";
      air_quality = "\${homeassistant_label.air_quality.id}";
      cameras = "\${homeassistant_label.cameras.id}";
    };
  };
}
