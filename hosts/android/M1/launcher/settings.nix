# Termux Launcher (com.termux.launcher.nix) UI settings, enforced by `m1-launcher`
# (`nix run .#m1-launcher -- --serial SERIAL plan|apply|dump`), from nix-android-extensions.
#
# One attrset per SharedPreferences store; `main` is the edition's main store. Keys left out
# are not touched, `null` removes a key, and `{ type = "long"; value = N; }` pins a type.
# Seeded from `dump` on v2.0.0-pre.10. Key names are the app's internal ones and can change
# between pre-releases: after an upgrade, run `plan` and re-seed from `dump` if keys moved.
# Applying restarts the launcher, which closes open terminal sessions.
{
  main = {
    app_haptics_enabled = true;
    app_launcher_animation_safe_mode = false;
    app_launcher_bw_icons = false;
    app_launcher_drawer_enabled = true;
    app_launcher_drawer_search_android_keyboard = false;
    app_launcher_drawer_search_on_open = false;
    app_launcher_drawer_view_type = "vertical";
    app_launcher_drawer_view_type_pinned = true;
    app_launcher_input_char = "%";
    app_launcher_most_used_page = true;
    app_launcher_notification_dots = true;
    app_launcher_start_in = "home";
    chrome_shared_global = true;
    clipboardEnable = true;
    crash_report_notifications_enabled = false;
    displayResolutionCustom = "1280x1024";
    displayResolutionExact = "1280x1024";
    displayResolutionMode = "scaled";
    extra_keys_text_all_caps = true;
    fancier_glass = true;
    fancier_glass_motion_light = true;
    fullscreen = false;
    gui_apps_starter_browser = true;
    gui_apps_starter_files = true;
    in_app_keyboard_key_popup = true;
    in_app_keyboard_tap_correction = true;
    keyboard_voice_language = "auto";
    keyboard_voice_mic_sensitivity = "normal";
    keyboard_voice_pause_ms = "600";
    keyboard_voice_polish = true;
    keyboard_voice_polish_level = "polished";
    keyboard_voice_silence_timeout_ms = "5000";
    keyboard_voice_sounds = true;
    # Only "custom" reads ~/.termux/keyboard/layout.xml (TLTR, hosts/droid/M1/home-manager.nix);
    # any other value shows a bundled layout and ignores the file.
    terl_keyboard_layout = "custom";
    terl_keyboard_layout_base = "qwerty"; # shown if the file is missing
    lazy_mode = true;
    # "Linux apps open in": each app gets its own window beside the terminal ones, instead of
    # all sharing the X11 desktop, and new shells get WAYLAND_DISPLAY. "x11" goes back.
    linux_display_backend = "wayland";
    log_level = 1;
    "look.depth" = 27;
    "look.frost" = 5;
    "look.grain" = 7;
    "look.opacity" = 60;
    "look.shine" = 60;
    look_grid_margin_global = true;
    low_memory_preset = false;
    nerd_icons = true;
    page_bar_look = "marks";
    pass_ctrl_space_to_android = false;
    "place.home_layout" = false;
    priv_allow_shell_fallback = true;
    priv_lane_enabled = true;
    priv_master_enabled = true;
    priv_prefer_shizuku = true;
    show_in_recents_when_not_default = true;
    split_pane_controls = true;
    status_place = "pane";
    surface_glass_controls_format = 6;
    surface_glass_edge_share = 25;
    surface_glass_motion = "mist";
    surface_glass_position = 75;
    surface_glass_tint = "scheme";
    surface_material = "frost";
    tai_api_auth_required = true;
    tai_lan_enabled = false;
    tai_openai_auto_load = true;
    "terl.look.corners" = 0;
    # The Clear look, for a see-through terminal. look.depth and look.shine are its own values.
    "terl.look.id" = "minimal";
    "terl.look.own.control-bar.blur" = null; # a value here would override Clear's blur
    "terl.look.tint" = "auto";
    terl_ai_page = true;
    terl_bar_rail_side = "right";
    terl_bar_status_last = "top";
    terl_bar_status_place = "top";
    terl_dock_sets = 1;
    terl_drawer_tool = false;
    terl_frame_single_pane_pinned = true;
    terl_window_look_pinned = true;
    terminal_clipboard_cleanup = true;
    terminal_engine = "ghostty";
    terminal_margin_adjustment = true;
    terminal_osc52_clipboard_read_enabled = true;
    terminal_padding_fill = true;
    terminal_pane_gap = 8;
    touchMode = "2";
    use_system_wallpaper = true;
    wall_terminal_page_id = 2;
    wallpaper_parallax = true;
    x11_android_keyboard = false;
    x11_display_autostart = false;
    x11_display_command = "termux-x11 :0";
    x11_display_dpi = 312;
    x11_drawer_apps = true;
    x11_force_bgra = false;
    x11_keyboard_follows_text = true;
    x11_legacy_drawing = false;
    x11_runtime_badge = "termux";
    x11_set_display_env = true;
    x11_window_manager = "openbox";
  };
  dock_layouts = {
    "bar.home.outline" = "off";
    "bar.home.reflection" = "off";
    "bar.home.row.1" = "apps";
    "bar.home.row.1.show" = "always, every page";
    "bar.home.row.2" = "marks*40% .*30% (search*10% divider weather*20%)";
    "bar.home.row.2.show" = "always, every page";
    format = "4";
  };
  layouts = {
    home = "{\"version\":1,\"dock_design\":\"glass_tray\",\"portrait\":{\"dress.status_bar\":false},\"landscape\":{\"dress.status_bar\":false}}";
    sizes = "{\"version\":1,\"icon_size\":\"m\",\"portrait\":{},\"landscape\":{}}";
    terminal = "{\"version\":1,\"portrait\":{},\"landscape\":{}}";
    terminal_minimal = "{\"version\":1,\"portrait\":{},\"landscape\":{}}";
  };
  termux_privileged_policy = {
    priv_backend = "auto";
  };
}
