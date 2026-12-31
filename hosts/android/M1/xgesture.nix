# XGesture (com.slideindex.app) full configuration for M1.
# Applied by `nix run .#m1-xgesture -- --serial SERIAL plan|apply|dump`.
# Reconciles slide_index_settings.preferences_pb (settings, trigger handles,
# gesture rules), startup mirror XMLs, dock, multitouch, and physical keys.
#
# Layout:
#   - Both sides (10%-80% height): Short in = Back, Long in = Previous app
#   - Right edge (navigation & one-handed): Quick Launcher, Notification Center,
#     Floating Pointer, App Index, Lock Screen, Task Switcher
#   - Left edge (power-user AI/text): Clipboard, Quick Settings, Screen Translate,
#     Universal Copy, Regional Screenshot, Search Panel (short or long diagonal down)
#   - Bottom edge (enabled): Home, Recents, Free-window hover, Task Switcher
#   - Swipe length: 60-180dp is short, 180dp and up is long (XGesture caps long at 320dp)
#   - Sides stop at 80%: the corner wheels take the bottom 147dp of each side by default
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

    # Search panel as an app launcher: start empty, and Enter opens the top app match
    # (it falls back to a web search when nothing matches).
    search_panel_input_behavior = "CLEAR"; # default KEEP: reopens with the last query
    search_panel_enter_action = "FIRST_CANDIDATE"; # default SEARCH_ENGINE
    search_panel_app_search_enabled = true;
    # Apps only; the other sections stay reachable by prefix (`file `, `contact `, ...).
    search_panel_contact_search_enabled = false;
    search_panel_file_search_enabled = false;
    search_panel_settings_search_enabled = false;
    search_panel_shortcut_search_enabled = false;
    search_panel_clipboard_search_enabled = false;
    search_panel_web_suggestions_enabled = false;
  };

  triggers = {
    left.default = {
      topFraction = 0.1;
      heightFraction = 0.7;
      enabled = true;
      alignOppositeSide = true;
      alignOppositeDesign = true;
      alignOppositeGestures = false;
      shortSwipeDistanceDp = 60.0;
      longSwipeDistanceDp = 180.0;
      passthrough = false;
    };
    right.default = {
      topFraction = 0.1;
      heightFraction = 0.7;
      enabled = true;
      alignOppositeSide = true;
      alignOppositeDesign = true;
      alignOppositeGestures = false;
      shortSwipeDistanceDp = 60.0;
      longSwipeDistanceDp = 180.0;
      passthrough = false;
    };
    bottom.default = {
      topFraction = 0.05;
      heightFraction = 0.9;
      enabled = true;
      alignOppositeSide = false;
      alignOppositeDesign = false;
      alignOppositeGestures = false;
      shortSwipeDistanceDp = 60.0;
      longSwipeDistanceDp = 180.0;
      passthrough = false;
    };
    top.default = {
      topFraction = 0.0;
      heightFraction = 1.0;
      enabled = false;
      alignOppositeSide = false;
      alignOppositeDesign = false;
      alignOppositeGestures = false;
      shortSwipeDistanceDp = 60.0;
      longSwipeDistanceDp = 120.0;
      passthrough = false;
    };
  };

  replaceRules = true;

  gestures =
    builtins.concatLists [
      # Shared navigation muscle memory on both left & right edges
      (bothEdges {
        trigger = "short_swipe_in";
        action = "back";
      })
      (bothEdges {
        trigger = "long_swipe_in";
        action = "previous_app";
      })
      (bothEdges {
        trigger = "short_single_tap";
        action = "click_passthrough";
      })
    ]
    ++ [
      # Right edge: navigation & one-handed cursor
      {
        side = "right";
        trigger = "short_swipe_up_right";
        action = "floating_pointer";
      }
      {
        side = "right";
        trigger = "short_swipe_up";
        action = "quick_launcher";
        body = "default";
        triggerMode = "on_release";
      }
      {
        side = "right";
        trigger = "short_swipe_down";
        action = "widget_component";
        body = "notification_center";
        triggerMode = "on_release";
      }
      {
        side = "right";
        trigger = "long_swipe_up";
        action = "open_index";
        triggerMode = "continuous";
      }
      {
        side = "right";
        trigger = "long_swipe_down";
        action = "lock_screen";
      }
      {
        side = "right";
        trigger = "long_swipe_down_right";
        action = "task_switcher";
      }

      # Left edge: power-user AI / text / capture tools
      {
        side = "left";
        trigger = "short_swipe_up";
        action = "open_clipboard_panel";
      }
      {
        side = "left";
        trigger = "short_swipe_down";
        action = "open_quick_settings";
      }
      {
        side = "left";
        trigger = "short_swipe_up_right";
        action = "screen_translate";
      }
      {
        side = "left";
        trigger = "long_swipe_up";
        action = "universal_copy";
      }
      {
        side = "left";
        trigger = "long_swipe_down";
        action = "regional_screenshot_pick";
      }
      {
        side = "left";
        trigger = "short_swipe_down_right";
        action = "search_panel";
      }
      {
        side = "left";
        trigger = "long_swipe_down_right";
        action = "search_panel";
      }

      # Bottom edge (enabled)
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

      # Top edge (disabled)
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

  multitouch = {
    defaults_merged = true;
    gesture_entries.json = [
      {
        id = "default_pinch3";
        kind = "PINCH";
        fingers = 3;
        action = "5\u001f"; # home
        area = "anywhere";
      }
      {
        id = "default_spread3";
        kind = "SPREAD";
        fingers = 3;
        action = "24\u001f"; # screenshot
        area = "anywhere";
      }
      {
        id = "default_down3";
        kind = "SWIPE_DOWN";
        fingers = 3;
        action = "4\u001f"; # back
        area = "anywhere";
      }
      {
        id = "default_up3";
        kind = "SWIPE_UP";
        fingers = 3;
        action = "21\u001f"; # open_notifications
        area = "anywhere";
      }
      {
        id = "default_right3";
        kind = "SWIPE_RIGHT";
        fingers = 3;
        action = "20\u001f"; # previous_app
        area = "anywhere";
      }
      {
        id = "default_pinch4";
        kind = "PINCH";
        fingers = 4;
        action = "6\u001f"; # recents
        area = "anywhere";
      }
      {
        id = "default_ccw4";
        kind = "ROTATE_COUNTER_CLOCKWISE";
        fingers = 4;
        action = "23\u001f"; # lock_screen
        area = "anywhere";
      }
    ];
  };

  physicalKey = {
    enabled = false;
  };
}
