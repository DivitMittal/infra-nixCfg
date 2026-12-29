-- Minimal event-driven Spaces indicator replacing Spaceman.app.
-- Uses hs.spaces directly (in-process SkyLight/CoreGraphics, zero polling).
local M = {}

local SETTINGS_KEY = "spaceman.labels"
local DEFAULT_FONT = (Font and Font.default) or "Menlo"
local FONT_SIZE = 13

-- Stop previous instances cleanly across Hammerspoon reloads.
if _G._spaceman then
  if _G._spaceman.spaceWatcher then
    _G._spaceman.spaceWatcher:stop()
  end
  if _G._spaceman.screenWatcher then
    _G._spaceman.screenWatcher:stop()
  end
  if _G._spaceman.menubar then
    _G._spaceman.menubar:delete()
  end
end

local menubar = hs.menubar.new(true, "hm.spaceman")

local function loadLabels()
  local saved = hs.settings.get(SETTINGS_KEY)
  if type(saved) == "table" then
    return saved
  end
  return {}
end

local function saveLabels(labels)
  hs.settings.set(SETTINGS_KEY, labels)
end

local function getDisplaysAndSpaces()
  local all = hs.spaces.allSpaces() or {}
  local screens = hs.screen.allScreens() or {}
  local focused = hs.spaces.focusedSpace()
  local labels = loadLabels()
  local displays = {}

  for di, scr in ipairs(screens) do
    local uuid = scr:getUUID()
    local raw = all[uuid] or {}
    local userSpaces = {}
    local pos = 0
    for _, sid in ipairs(raw) do
      if hs.spaces.spaceType(sid) == "user" then
        pos = pos + 1
        local key = tostring(sid)
        local custom = labels[key]
        local short = (custom and custom ~= "") and custom or tostring(pos)
        userSpaces[#userSpaces + 1] = {
          id = sid,
          displayIndex = di,
          pos = pos,
          short = short,
          custom = custom,
          active = (sid == focused),
        }
      end
    end
    if #userSpaces > 0 then
      displays[#displays + 1] = {
        index = di,
        name = scr:name(),
        spaces = userSpaces,
      }
    end
  end

  return displays, focused
end

local function renderTitle(displays)
  local parts = {}
  local activeColor = { white = 1.0 }
  local inactiveColor = { white = 0.55 }
  local sepColor = { white = 0.35 }

  for di, disp in ipairs(displays) do
    if di > 1 then
      parts[#parts + 1] = {
        " | ",
        { font = { name = DEFAULT_FONT, size = FONT_SIZE }, color = sepColor },
      }
    end
    for si, sp in ipairs(disp.spaces) do
      if si > 1 then
        parts[#parts + 1] = {
          " ",
          { font = { name = DEFAULT_FONT, size = FONT_SIZE }, color = sepColor },
        }
      end
      local text = sp.active and ("[" .. sp.short .. "]") or sp.short
      parts[#parts + 1] = {
        text,
        {
          font = { name = DEFAULT_FONT, size = FONT_SIZE },
          color = sp.active and activeColor or inactiveColor,
        },
      }
    end
  end

  if #parts == 0 then
    menubar:setTitle("?")
    return
  end

  local styled = hs.styledtext.new(parts[1][1], parts[1][2])
  for i = 2, #parts do
    styled = styled .. hs.styledtext.new(parts[i][1], parts[i][2])
  end
  menubar:setTitle(styled)
end

local function renameSpace(sid, current)
  hs.focus()
  local btn, text = hs.dialog.textPrompt(
    "Rename Space",
    "Short label for space " .. tostring(sid) .. " (leave blank to reset):",
    current or "",
    "Save",
    "Cancel"
  )
  if btn ~= "Save" then
    return
  end
  local labels = loadLabels()
  local key = tostring(sid)
  if text and text ~= "" then
    labels[key] = text
  else
    labels[key] = nil
  end
  saveLabels(labels)
  M.refresh()
end

local function buildMenu()
  local displays, focused = getDisplaysAndSpaces()
  local items = {}

  for di, disp in ipairs(displays) do
    if di > 1 then
      items[#items + 1] = { title = "-" }
    end
    items[#items + 1] = {
      title = string.format("Display %d — %s", disp.index, disp.name or "?"),
      disabled = true,
    }
    for _, sp in ipairs(disp.spaces) do
      local title = sp.custom
          and string.format("Space %d: %s", sp.pos, sp.custom)
        or string.format("Space %d", sp.pos)
      items[#items + 1] = {
        title = title,
        checked = sp.active,
        fn = function()
          hs.spaces.gotoSpace(sp.id)
        end,
      }
    end
  end

  items[#items + 1] = { title = "-" }
  if focused then
    local labels = loadLabels()
    items[#items + 1] = {
      title = "Rename Active Space…",
      fn = function()
        renameSpace(focused, labels[tostring(focused)])
      end,
    }
  end
  items[#items + 1] = {
    title = "Refresh",
    fn = function()
      M.refresh()
    end,
  }
  return items
end

function M.refresh()
  local displays = getDisplaysAndSpaces()
  renderTitle(displays)
end

menubar:setMenu(buildMenu)

local spaceWatcher = hs.spaces.watcher.new(function()
  M.refresh()
end)
local screenWatcher = hs.screen.watcher.new(function()
  M.refresh()
end)

spaceWatcher:start()
screenWatcher:start()

_G._spaceman = {
  menubar = menubar,
  spaceWatcher = spaceWatcher,
  screenWatcher = screenWatcher,
}

M.refresh()
return M
