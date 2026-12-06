-- Device-local UI choices override these defaults. Configure provider/model/key there.
return {
    features = {
        -- Stream responses on the phone rather than waiting for the full reply.
        enable_streaming = true,
        stream_auto_scroll = true,
        render_markdown = true,
        markdown_font_size = 20,
        auto_check_updates = false,
        enable_web_search = false,
        -- These actions use the selected passage, not a scan of the whole library.
        enable_book_text_extraction = "never",
        enable_library_scanning = "never",
        enable_advanced_stats = "never",
        trusted_providers = {},
    },
}
