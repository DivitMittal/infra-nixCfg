-- Run the startup patch with in-memory KOReader settings.
local root = assert(arg[1], "pass the payload directory")
local function settings(data)
    return {
        data = data,
        readSetting = function(self, key, default)
            local value = self.data[key]
            if value == nil then return default end
            return value
        end,
        saveSetting = function(self, key, value) self.data[key] = value end,
        flush = function(self) self.flushes = (self.flushes or 0) + 1 end,
    }
end

G_reader_settings = settings({
    copt_font_size = 31,
    kopt_page_scroll = 1,
    plugins_disabled = { fastreader = true, chess = true },
    exporter = { json = { enabled = true }, markdown = { custom = "retained" } },
    vocabulary_builder = { custom = "retained" },
})
local profiles = settings({ ["Personal"] = { font_size = 30 } })
local fastreader = settings({ ovp_alignment_enabled = false, custom = "retained" })
package.preload.datastorage = function()
    return {
        getSettingsDir = function() return root .. "/settings" end,
        getFullDataDir = function() return "/sdcard/koreader" end,
    }
end
package.preload.luasettings = function()
    return { open = function(_, path)
        if path == root .. "/settings/fastreader.lua" then return fastreader end
        assert(path == root .. "/settings/profiles.lua")
        return profiles
    end }
end

local function apply() dofile(root .. "/patches/2-m1-reading.lua") end
apply()
local current = G_reader_settings.data
assert(current.plugins_disabled.fastreader == nil and current.plugins_disabled.chess)
assert(current.copt_font_size == 31 and current.kopt_page_scroll == 1)
assert(current.exporter.markdown.enabled and current.exporter.markdown.export_backlinks)
assert(current.exporter.json.enabled and current.exporter.markdown.custom == "retained")
assert(current.exporter.clipping_dir == "/sdcard/koreader/exports")
assert(current.vocabulary_builder.with_context and current.vocabulary_builder.custom == "retained")
assert(profiles.data["Personal"].font_size == 30)
assert(profiles.data["M1 Paper original"].kopt_text_wrap == 0)
assert(profiles.data["M1 Paper reflow"].kopt_text_wrap == 1)
assert(fastreader.data.rsvp_speed == 300 and fastreader.data.words_preview_count == 1)
assert(fastreader.data.tap_to_launch_enabled == false and fastreader.data.ovp_alignment_enabled == false)
assert(fastreader.data.custom == "retained")
fastreader.data.rsvp_speed = 420
fastreader.data.tap_to_launch_enabled = true
apply()
assert(fastreader.flushes == 1 and profiles.flushes == 2)
assert(fastreader.data.rsvp_speed == 420 and fastreader.data.tap_to_launch_enabled == true)

local plugin = root .. "/plugins/koassistant.koplugin/"
local config = dofile(plugin .. "configuration.lua")
assert(config.features.enable_streaming and not config.features.auto_check_updates)
assert(config.features.enable_book_text_extraction == "never" and config.api_key == nil)
assert(#dofile(plugin .. "custom_actions.lua") == 5)
print("M1 KOReader: RSVP seeding, preference preservation and workflows pass")
