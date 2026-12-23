# Baseline Home Assistant areas. Optional temperature/humidity entity bindings
# default to "" (coerced to null) because Terranix omits null attributes from
# config.tf.json; a fresh instance plans cleanly before sensors are onboarded.
_: {
  variable = {
    desk_temperature_entity_id = {
      type = "string";
      default = "";
      nullable = true;
      description = "Optional DHT11/WLED temperature sensor entity_id bound to the Desk area.";
    };
    desk_humidity_entity_id = {
      type = "string";
      default = "";
      nullable = true;
      description = "Optional DHT11/WLED humidity sensor entity_id bound to the Desk area.";
    };
  };

  resource.homeassistant_area = {
    desk = {
      id = "desk";
      name = "Desk";
      icon = "mdi:desk";
      labels = ["\${homeassistant_label.managed_by_tofu.id}"];
      temperature_entity_id = "\${var.desk_temperature_entity_id != null && var.desk_temperature_entity_id != \"\" ? var.desk_temperature_entity_id : null}";
      humidity_entity_id = "\${var.desk_humidity_entity_id != null && var.desk_humidity_entity_id != \"\" ? var.desk_humidity_entity_id : null}";
    };
    living_room = {
      id = "living_room";
      name = "Living Room";
      icon = "mdi:sofa";
      labels = ["\${homeassistant_label.managed_by_tofu.id}"];
    };
    home = {
      id = "home";
      name = "Home";
      icon = "mdi:home";
      labels = ["\${homeassistant_label.managed_by_tofu.id}"];
    };
    study = {
      id = "study";
      name = "Study";
      icon = "mdi:bookshelf";
      labels = ["\${homeassistant_label.managed_by_tofu.id}"];
    };
    stairs = {
      id = "stairs";
      name = "Second Floor Stairs";
      icon = "mdi:stairs";
      labels = ["\${homeassistant_label.managed_by_tofu.id}"];
    };
  };

  output.area_ids = {
    description = "Declared Home Assistant area IDs.";
    value = {
      desk = "\${homeassistant_area.desk.id}";
      living_room = "\${homeassistant_area.living_room.id}";
      home = "\${homeassistant_area.home.id}";
      study = "\${homeassistant_area.study.id}";
      stairs = "\${homeassistant_area.stairs.id}";
    };
  };
}
