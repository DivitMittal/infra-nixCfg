# Floors and rooms. The house starts on the first floor. The ground floor is
# someone else's. Each staircase belongs to the floor it leads up to.
{lib, ...}: let
  managed = ["\${homeassistant_label.managed_by_tofu.id}"];
  floors = {
    first_floor = {
      name = "First Floor";
      level = 1;
      icon = "mdi:home-floor-1";
    };
    second_floor = {
      name = "Second Floor";
      level = 2;
      icon = "mdi:home-floor-2";
    };
  };
  areas = {
    first_floor_stairs = {
      name = "First Floor Stairs";
      icon = "mdi:stairs";
      floor = "first_floor";
    };
    bedroom = {
      name = "First Floor Bedroom";
      icon = "mdi:bed";
      floor = "first_floor";
    };
    kitchen = {
      name = "Kitchen";
      icon = "mdi:silverware-fork-knife";
      floor = "first_floor";
    };
    dining = {
      name = "Dining";
      icon = "mdi:table-chair";
      floor = "first_floor";
    };
    balcony = {
      name = "Balcony";
      icon = "mdi:balcony";
      floor = "first_floor";
    };
    second_floor_stairs = {
      name = "Second Floor Stairs";
      icon = "mdi:stairs";
      floor = "second_floor";
    };
    study = {
      name = "Study";
      icon = "mdi:desk";
      floor = "second_floor";
      temperature_entity_id = "\${var.study_temperature_entity_id != \"\" ? var.study_temperature_entity_id : null}";
      humidity_entity_id = "\${var.study_humidity_entity_id != \"\" ? var.study_humidity_entity_id : null}";
    };
    second_floor_bedroom = {
      name = "Second Floor Bedroom";
      icon = "mdi:bed";
      floor = "second_floor";
    };
  };
  mkArea = id: area:
    removeAttrs area ["floor"]
    // {
      inherit id;
      floor_id = "\${homeassistant_floor.${area.floor}.id}";
      labels = managed;
    };
in {
  # Set either to "" on a fresh instance, before WLED's sensors exist.
  variable = {
    study_temperature_entity_id = {
      type = "string";
      default = "sensor.desk_temperature";
      description = "Temperature sensor shown for the Study area.";
    };
    study_humidity_entity_id = {
      type = "string";
      default = "sensor.desk_ambient_light_humidity";
      description = "Humidity sensor shown for the Study area.";
    };
  };

  resource.homeassistant_floor = lib.mapAttrs (id: floor: floor // {inherit id;}) floors;

  resource.homeassistant_area = lib.mapAttrs mkArea areas;

  # Used by scaffolding.nix to resolve area_key.
  locals.area_id_by_key = lib.mapAttrs (id: _: "\${homeassistant_area.${id}.id}") areas;

  output.area_ids = {
    description = "Declared Home Assistant area IDs.";
    value = "\${local.area_id_by_key}";
  };
}
