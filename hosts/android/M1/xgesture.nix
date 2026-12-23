# XGesture (com.slideindex.app) full configuration for M1.
# Applied by `nix run .#m1-xgesture -- --serial SERIAL plan|apply|dump`.
# Reconciles slide_index_settings.preferences_pb (settings, trigger handles,
# gesture rules), startup mirror XMLs, dock, multitouch, and physical keys.
let
  bothEdges = rule: [
    (rule // {side = "left";})
    (rule // {side = "right";})
  ];
in {
  enable = true;

  settings = {
    service_enabled = true;
    privilege_mode = "root";
    accessibility_keep_alive = true;
    hide_from_recents = true;
    onboarding_completed = true;
    corner_gesture_enabled = true;
    predictive_back_enabled = true;
    system_gesture_takeover_sides = true;
    system_gesture_takeover_bottom = true;
    system_gesture_takeover_top = false;
    gesture_hint_style = 0;
    shake_gestures_enabled = false;
    float_ball_enabled = false;
    float_ball_instant_translate = true;
    clipboard_ime_auto_show = false;
    custom_color_enabled = true;
    dynamic_color_enabled = true;
    bottom_nav_mode_id = 1;
    bottom_nav_style_id = 1;
    bottom_nav_rail_expanded = false;
    page_transition_style = 1;
    trigger_layout_preview_enabled = true;
    ocr_download_wifi_only = false;
  };

  triggers = {
    left.default = {
      topFraction = 0.3;
      heightFraction = 0.38;
      enabled = true;
      alignOppositeSide = true;
      alignOppositeDesign = true;
      alignOppositeGestures = true;
      shortSwipeDistanceDp = 60.0;
      longSwipeDistanceDp = 120.0;
      passthrough = false;
    };
    right.default = {
      topFraction = 0.3;
      heightFraction = 0.38;
      enabled = true;
      alignOppositeSide = true;
      alignOppositeDesign = true;
      alignOppositeGestures = true;
      shortSwipeDistanceDp = 60.0;
      longSwipeDistanceDp = 120.0;
      passthrough = false;
    };
    bottom.default = {
      topFraction = 0.05;
      heightFraction = 0.9;
      enabled = false;
      alignOppositeSide = false;
      alignOppositeDesign = false;
      alignOppositeGestures = true;
      shortSwipeDistanceDp = 60.0;
      longSwipeDistanceDp = 120.0;
      passthrough = false;
    };
    top.default = {
      topFraction = 0.0;
      heightFraction = 1.0;
      enabled = false;
      alignOppositeSide = false;
      alignOppositeDesign = false;
      alignOppositeGestures = true;
      shortSwipeDistanceDp = 60.0;
      longSwipeDistanceDp = 120.0;
      passthrough = false;
    };
  };

  gestures =
    builtins.concatLists [
      (bothEdges {
        trigger = "short_swipe_in";
        action = "back";
      })
      (bothEdges {
        trigger = "short_swipe_up_right";
        action = "floating_pointer";
      })
      (bothEdges {
        trigger = "short_swipe_up";
        action = "quick_launcher";
        body = "default";
        triggerMode = "on_release";
      })
      (bothEdges {
        trigger = "short_swipe_down";
        action = "widget_component";
        body = "notification_center";
        triggerMode = "on_release";
      })
      (bothEdges {
        trigger = "short_single_tap";
        action = "click_passthrough";
      })
      (bothEdges {
        trigger = "long_swipe_in";
        action = "back";
      })
      (bothEdges {
        trigger = "long_swipe_down_right";
        action = "task_switcher";
      })
      (bothEdges {
        trigger = "long_swipe_up";
        action = "open_index";
        triggerMode = "continuous";
      })
      (bothEdges {
        trigger = "long_swipe_down";
        action = "quick_launcher";
      })
    ]
    ++ [
      {
        side = "bottom";
        trigger = "short_swipe_in";
        action = "home";
      }
      {
        side = "bottom";
        trigger = "short_swipe_down_right";
        action = "task_switcher";
        triggerMode = "on_release";
      }
      {
        side = "bottom";
        trigger = "short_single_tap";
        action = "click_passthrough";
      }
      {
        side = "bottom";
        trigger = "long_swipe_in";
        action = "recents";
      }
      {
        side = "bottom";
        trigger = "short_swipe_in_hover";
        action = "free_window_current_app";
      }
      {
        side = "top";
        trigger = "short_single_tap";
        action = "click_passthrough";
      }
    ];

  dock = {
    dock_enabled = false;
    dock_edge = "Bottom";
    dock_hide_in_landscape = true;
    dock_hide_when_ime_visible = true;
    dock_show_status_bar = true;
    dock_show_recent_apps = true;
    dock_show_pinned_actions = true;
    dock_show_toolbar = true;
    dock_app_long_press_menu = true;
    dock_collapse_on_outside_touch = false;
    dock_max_pinned_items = 4;
    dock_max_recent_apps = 4;
    dock_background_color = "texture:aurora_mist";
  };

  physicalKey = {
    enabled = false;
  };
}
