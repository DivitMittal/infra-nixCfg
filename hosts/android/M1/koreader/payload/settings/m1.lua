-- Managed M1 defaults. Typography is left to KOReader and per-book choices on the
-- phone; only workflow plugins, exports, vocabulary and named profiles are owned.
return {
    globals = {
        -- Keep PDF equations/figures intact by default; reflow is a separate profile.
        kopt_text_wrap = 0,
        kopt_trim_page = 1,
        default_highlight_action = "ask",
    },
    plugins = {
        "koassistant", "fastreader", "exporter", "profiles", "gestures", "opds",
        "newsdownloader", "vocabbuilder", "statistics",
    },
    -- FastReader (RSVP) defaults are seeded only when absent, so speed and
    -- word-count changes made in its menu survive restarts.
    fastreader = {
        rsvp_speed = 300,
        words_preview_count = 1,
        ovp_alignment_enabled = true,
        show_position_indicator = true,
        -- Tap-to-launch would steal ordinary taps used for page turns and menus.
        tap_to_launch_enabled = false,
    },
    profiles = {
        ["M1 Paper original"] = {
            settings = {
                name = "M1 Paper original", registered = true,
                order = { "kopt_text_wrap", "kopt_trim_page" },
            },
            kopt_text_wrap = 0, kopt_trim_page = "auto",
        },
        ["M1 Paper reflow"] = {
            settings = {
                name = "M1 Paper reflow", registered = true,
                order = { "kopt_text_wrap" },
            },
            kopt_text_wrap = 1,
        },
    },
}
