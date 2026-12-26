-- Lightweight CPU temp, live clock, package power, throttle & RAM indicator
-- replacing Hot.app and Stats.app on Intel Macs.
-- Samples slowly (every 30s) via hs.task directly (no shell forks).
local M = {}

local SMC_BIN = "@smcBin@"
local PMSET_BIN = "/usr/bin/pmset"
local VM_STAT_BIN = "/usr/bin/vm_stat"
local SYSCTL_BIN = "/usr/sbin/sysctl"
local SUDO_BIN = "/usr/bin/sudo"
local POWERMETRICS_BIN = "/usr/bin/powermetrics"
local POWERMETRICS_ARGS = { "-n", POWERMETRICS_BIN, "--samplers", "cpu_power", "-n", "1", "-i", "200" }

local TEMP_KEYS = { "TC0F", "TC0E", "TCXC", "TC0P" }
local REFRESH_SECONDS = 30
local DEFAULT_FONT = (Font and Font.default) or "Menlo"
local FONT_SIZE = 13

-- Fixed fan presets matching hosts/darwin/L1/services/smc-fans-sudo.nix.
-- MacBookPro16,1 uses F0Md/F1Md (ui8: 00=auto, 01=forced) and little-endian
-- IEEE-754 float32 targets on F0Tg/F1Tg.
local FAN_PRESETS = {
  {
    label = "Auto (macOS)",
    cmds = {
      { "-k", "F0Md", "-w", "00" },
      { "-k", "F1Md", "-w", "00" },
    },
    isAuto = true,
  },
  {
    label = "Quiet (1836 / 1700 RPM)",
    cmds = {
      { "-k", "F0Md", "-w", "01" },
      { "-k", "F1Md", "-w", "01" },
      { "-k", "F0Tg", "-w", "0080e544" },
      { "-k", "F1Tg", "-w", "0080d444" },
    },
  },
  {
    label = "Medium (3726 / 3450 RPM)",
    cmds = {
      { "-k", "F0Md", "-w", "01" },
      { "-k", "F1Md", "-w", "01" },
      { "-k", "F0Tg", "-w", "00e06845" },
      { "-k", "F1Tg", "-w", "00a05745" },
    },
  },
  {
    label = "High (4671 / 4325 RPM)",
    cmds = {
      { "-k", "F0Md", "-w", "01" },
      { "-k", "F1Md", "-w", "01" },
      { "-k", "F0Tg", "-w", "00f89145" },
      { "-k", "F1Tg", "-w", "00288745" },
    },
  },
  {
    label = "Max (5616 / 5200 RPM)",
    cmds = {
      { "-k", "F0Md", "-w", "01" },
      { "-k", "F1Md", "-w", "01" },
      { "-k", "F0Tg", "-w", "0080af45" },
      { "-k", "F1Tg", "-w", "0080a245" },
    },
  },
}

-- Stop previous instances cleanly across Hammerspoon reloads.
if _G._thermals then
  if _G._thermals.timer then
    _G._thermals.timer:stop()
  end
  if _G._thermals.sleepWatcher then
    _G._thermals.sleepWatcher:stop()
  end
  if _G._thermals.menubar then
    _G._thermals.menubar:delete()
  end
end

local menubar = hs.menubar.new(true, "hm.thermals")
local state = {
  tempC = nil,
  tempKey = nil,
  freqGHz = nil,
  pkgWatts = nil,
  pkgSource = nil,
  ramPct = nil,
  ramUsedGB = nil,
  ramTotalGB = nil,
  schedLimit = nil,
  speedLimit = nil,
  xcpmMaxGHz = nil,
  fans = nil,
  pmAllowed = true,
  inFlight = false,
}

-- Fetch static total RAM once.
local totalMemBytes = tonumber((hs.execute(SYSCTL_BIN .. " -n hw.memsize") or ""):match("(%d+)"))
if totalMemBytes and totalMemBytes > 0 then
  state.ramTotalGB = totalMemBytes / (1024 * 1024 * 1024)
end

local function parseSmcFloat(out)
  if not out then
    return nil
  end
  local v = out:match("%]%s*([%-%d%.]+)")
  return v and tonumber(v) or nil
end

local function parseSmcFans(out)
  if not out then
    return nil
  end
  local fans = {}
  local cur
  for line in out:gmatch("[^\r\n]+") do
    local idx = line:match("^Fan #(%d+):")
    if idx then
      cur = { idx = tonumber(idx) }
      fans[#fans + 1] = cur
    elseif cur then
      local spd = line:match("Current speed%s*:%s*(%d+)")
      if spd then
        cur.rpm = tonumber(spd)
      end
      local tgt = line:match("Target speed%s*:%s*(%d+)")
      if tgt then
        cur.target = tonumber(tgt)
      end
      local mode = line:match("Mode%s*:%s*(%S+)")
      if mode then
        cur.mode = mode
      end
    end
  end
  return #fans > 0 and fans or nil
end

local fanBusy = false

local function applyFanPreset(preset)
  -- Overlapping presets would interleave their writes and mix speeds.
  if fanBusy then
    hs.alert.show("Fan change already in progress")
    return
  end
  fanBusy = true

  local function done()
    fanBusy = false
    hs.timer.doAfter(0.5, M.refresh)
  end

  local function run(cmds, onDone, onFail)
    local function step(i)
      local smcArgs = cmds[i]
      if not smcArgs then
        onDone()
        return
      end
      local args = { "-n", SMC_BIN }
      for _, a in ipairs(smcArgs) do
        args[#args + 1] = a
      end
      local task = hs.task.new(SUDO_BIN, function(exitCode, stdOut)
        -- smc exits 0 even when a write fails; it only prints "Error: ...".
        if exitCode ~= 0 then
          onFail("run hts for sudoers")
        elseif (stdOut or ""):find("Error", 1, true) then
          onFail("SMC rejected the write")
        else
          step(i + 1)
        end
      end, args)
      if not task or not task:start() then
        onFail("could not launch smc")
      end
    end
    step(1)
  end

  run(preset.cmds, done, function(reason)
    hs.alert.show("Fan control failed: " .. reason)
    if preset.isAuto then
      done()
      return
    end
    -- Don't leave the fans forced at a half-applied speed. Release each fan on
    -- its own so a failure on one doesn't skip the other.
    local auto = FAN_PRESETS[1].cmds
    local function release(i)
      if not auto[i] then
        done()
        return
      end
      local function nextFan()
        release(i + 1)
      end
      run({ auto[i] }, nextFan, nextFan)
    end
    release(1)
  end)
end

local function parsePmsetTherm(out)
  if not out then
    return nil, nil
  end
  local sched = tonumber(out:match("CPU_Scheduler_Limit%s*=%s*(%d+)"))
  local speed = tonumber(out:match("CPU_Speed_Limit%s*=%s*(%d+)"))
  return sched, speed
end

local function parseVmStat(out)
  if not out or not totalMemBytes or totalMemBytes <= 0 then
    return nil, nil
  end
  local pageSize = tonumber(out:match("page size of (%d+) bytes")) or 4096
  local anon = tonumber(out:match("Anonymous pages:%s*(%d+)"))
  local purgeable = tonumber(out:match("Pages purgeable:%s*(%d+)")) or 0
  local wired = tonumber(out:match("Pages wired down:%s*(%d+)"))
  local compressed = tonumber(out:match("Pages occupied by compressor:%s*(%d+)")) or 0
  if not anon or not wired then
    return nil, nil
  end
  local usedPages = math.max(0, anon - purgeable) + wired + compressed
  local usedBytes = usedPages * pageSize
  return (usedBytes / totalMemBytes) * 100, usedBytes / (1024 * 1024 * 1024)
end

local function parsePowermetrics(out)
  if not out then
    return nil, nil
  end
  -- Intel powermetrics formats:
  --   "CPU Average frequency as fraction of nominal: 132.45% (3046.35 MHz)"
  --   "HW active frequency: 3046 MHz"
  --   "CPU Package Power: 12.34 W" or "Package Power: 12.34 W"
  local mhz = tonumber(out:match("CPU Average frequency as fraction of nominal:[^%(]*%(([%d%.]+)%s*MHz%)"))
    or tonumber(out:match("HW active frequency:%s*([%d%.]+)%s*MHz"))
    or tonumber(out:match("frequency:%s*([%d%.]+)%s*MHz"))
  local watts = tonumber(out:match("Package Power:%s*([%d%.]+)%s*W"))
  if not watts then
    local mw = tonumber(out:match("Package Power:%s*([%d%.]+)%s*mW"))
    if mw then
      watts = mw / 1000
    end
  end
  return mhz and (mhz / 1000) or nil, watts
end

local function pickColor()
  if (state.schedLimit and state.schedLimit < 100) or (state.tempC and state.tempC >= 82) or (state.ramPct and state.ramPct >= 90) then
    return { red = 1.0, green = 0.35, blue = 0.35 }
  end
  if (state.tempC and state.tempC >= 65) or (state.ramPct and state.ramPct >= 80) then
    return { red = 1.0, green = 0.72, blue = 0.25 }
  end
  return { white = 0.92 }
end

local function render()
  local chunks = {}
  chunks[#chunks + 1] = state.tempC and string.format("%d°C", math.floor(state.tempC + 0.5)) or "--°C"
  if state.freqGHz then
    chunks[#chunks + 1] = string.format("%.1fG", state.freqGHz)
  end
  if state.pkgWatts then
    chunks[#chunks + 1] = string.format("%dW", math.floor(state.pkgWatts + 0.5))
  end
  if state.ramPct then
    chunks[#chunks + 1] = string.format("%d%%", math.floor(state.ramPct + 0.5))
  end
  if state.schedLimit and state.schedLimit < 100 then
    chunks[#chunks + 1] = string.format("S%d%%", state.schedLimit)
  end

  menubar:setTitle(hs.styledtext.new(table.concat(chunks, " "), {
    font = { name = DEFAULT_FONT, size = FONT_SIZE },
    color = pickColor(),
  }))
end

local function queryTemp(index, done)
  local key = TEMP_KEYS[index]
  if not key then
    done(nil, nil)
    return
  end
  local task = hs.task.new(SMC_BIN, function(exitCode, stdOut)
    local val = (exitCode == 0) and parseSmcFloat(stdOut) or nil
    if val and val > 0 and val < 120 then
      done(val, key)
    else
      queryTemp(index + 1, done)
    end
  end, { "-k", key, "-r" })
  if not task or not task:start() then
    queryTemp(index + 1, done)
  end
end

local function querySmcPower(done)
  local task = hs.task.new(SMC_BIN, function(exitCode, stdOut)
    local val = (exitCode == 0) and parseSmcFloat(stdOut) or nil
    if val and val >= 0 and val < 300 then
      done(val)
    else
      done(nil)
    end
  end, { "-k", "PCPC", "-r" })
  if not task or not task:start() then
    done(nil)
  end
end

function M.refresh()
  if state.inFlight then
    return
  end
  state.inFlight = true

  local pending = 6
  local function finish()
    pending = pending - 1
    if pending == 0 then
      state.inFlight = false
      render()
    end
  end

  -- 1. CPU Die temperature (smc, ~9 ms)
  queryTemp(1, function(val, key)
    state.tempC = val
    state.tempKey = key
    finish()
  end)

  -- 1b. Fan RPM & mode (smc -f, ~9 ms, no sudo)
  local fanTask = hs.task.new(SMC_BIN, function(exitCode, stdOut)
    state.fans = (exitCode == 0) and parseSmcFans(stdOut) or nil
    finish()
  end, { "-f" })
  if not fanTask or not fanTask:start() then
    finish()
  end

  -- 2. Thermal / scheduler limits (pmset)
  local pmTask = hs.task.new(PMSET_BIN, function(exitCode, stdOut)
    if exitCode == 0 then
      local sched, speed = parsePmsetTherm(stdOut)
      state.schedLimit = sched
      state.speedLimit = speed
    end
    finish()
  end, { "-g", "therm" })
  if not pmTask or not pmTask:start() then
    finish()
  end

  -- 3. RAM usage (vm_stat, ~8 ms, Activity Monitor formula)
  local vmTask = hs.task.new(VM_STAT_BIN, function(exitCode, stdOut)
    if exitCode == 0 then
      local pct, usedGB = parseVmStat(stdOut)
      state.ramPct = pct
      state.ramUsedGB = usedGB
    end
    finish()
  end, {})
  if not vmTask or not vmTask:start() then
    finish()
  end

  -- 4. XCPM soft max clock ceiling (sysctl)
  local sysTask = hs.task.new(SYSCTL_BIN, function(exitCode, stdOut)
    if exitCode == 0 then
      local ratio = tonumber((stdOut or ""):match("(%d+)"))
      state.xcpmMaxGHz = ratio and (ratio / 10) or nil
    end
    finish()
  end, { "-n", "machdep.xcpm.soft_plimit_max_100mhz_ratio" })
  if not sysTask or not sysTask:start() then
    finish()
  end

  -- 5. Live CPU clock + package power (powermetrics via narrow NOPASSWD sudoers).
  -- Falls back to smc PCPC (~9 ms) for package power if sudoers isn't active yet.
  if state.pmAllowed then
    local pmetrics = hs.task.new(SUDO_BIN, function(exitCode, stdOut)
      if exitCode == 0 then
        local ghz, watts = parsePowermetrics(stdOut)
        state.freqGHz = ghz
        if watts then
          state.pkgWatts = watts
          state.pkgSource = "powermetrics"
          finish()
          return
        end
        querySmcPower(function(w)
          state.pkgWatts = w
          state.pkgSource = w and "smc PCPC" or nil
          finish()
        end)
      else
        state.freqGHz = nil
        state.pmAllowed = false -- re-try on manual refresh or reload
        querySmcPower(function(w)
          state.pkgWatts = w
          state.pkgSource = w and "smc PCPC" or nil
          finish()
        end)
      end
    end, POWERMETRICS_ARGS)
    if not pmetrics or not pmetrics:start() then
      querySmcPower(function(w)
        state.pkgWatts = w
        state.pkgSource = w and "smc PCPC" or nil
        finish()
      end)
    end
  else
    querySmcPower(function(w)
      state.pkgWatts = w
      state.pkgSource = w and "smc PCPC" or nil
      finish()
    end)
  end
end

local function buildMenu()
  local keyLabel = state.tempKey and (" (" .. state.tempKey .. ")") or ""
  local pkgLabel = state.pkgSource and (" (" .. state.pkgSource .. ")") or ""
  local ramStr = "n/a"
  if state.ramPct and state.ramUsedGB and state.ramTotalGB then
    ramStr = string.format("%.1f%% (%.1f / %.0f GB)", state.ramPct, state.ramUsedGB, state.ramTotalGB)
  elseif state.ramPct then
    ramStr = string.format("%.1f%%", state.ramPct)
  end
  local clockStr = state.freqGHz and string.format("%.2f GHz", state.freqGHz)
    or (state.pmAllowed and "n/a" or "run hts for sudoers")

  local menu = {
    {
      title = string.format(
        "CPU Die%s: %s",
        keyLabel,
        state.tempC and string.format("%.1f °C", state.tempC) or "n/a"
      ),
      disabled = true,
    },
    { title = "CPU Clock: " .. clockStr, disabled = true },
    {
      title = string.format(
        "CPU Package%s: %s",
        pkgLabel,
        state.pkgWatts and string.format("%.1f W", state.pkgWatts) or "n/a"
      ),
      disabled = true,
    },
    { title = "RAM Used: " .. ramStr, disabled = true },
    { title = "-" },
    {
      title = string.format(
        "Scheduler Limit: %s",
        state.schedLimit and (tostring(state.schedLimit) .. "%") or "n/a"
      ),
      disabled = true,
    },
    {
      title = string.format(
        "Speed Limit: %s",
        state.speedLimit and (tostring(state.speedLimit) .. "%") or "n/a"
      ),
      disabled = true,
    },
    {
      title = string.format(
        "XCPM Max Ceiling: %s",
        state.xcpmMaxGHz and string.format("%.1f GHz", state.xcpmMaxGHz) or "n/a"
      ),
      disabled = true,
    },
    { title = "-" },
  }

  local allAuto = false
  if state.fans and #state.fans > 0 then
    allAuto = true
    for _, f in ipairs(state.fans) do
      if f.mode ~= "auto" then
        allAuto = false
      end
      menu[#menu + 1] = {
        title = string.format(
          "Fan %d: %s RPM (%s)",
          f.idx,
          f.rpm and tostring(f.rpm) or "n/a",
          f.mode or "unknown"
        ),
        disabled = true,
      }
    end
  else
    menu[#menu + 1] = { title = "Fans: n/a", disabled = true }
  end

  local fanMenu = {}
  for _, preset in ipairs(FAN_PRESETS) do
    fanMenu[#fanMenu + 1] = {
      title = preset.label,
      checked = preset.isAuto and allAuto or false,
      fn = function()
        applyFanPreset(preset)
      end,
    }
  end
  menu[#menu + 1] = { title = "Set Fan Speed", menu = fanMenu }
  menu[#menu + 1] = { title = "-" }
  menu[#menu + 1] = {
    title = "Refresh Now (every " .. tostring(REFRESH_SECONDS) .. "s)",
    fn = function()
      state.pmAllowed = true
      M.refresh()
    end,
  }

  return menu
end

menubar:setMenu(buildMenu)

local timer = hs.timer.doEvery(REFRESH_SECONDS, M.refresh)
local sleepWatcher = hs.caffeinate.watcher.new(function(event)
  if event == hs.caffeinate.watcher.systemWillSleep then
    timer:stop()
  elseif event == hs.caffeinate.watcher.systemDidWake then
    state.pmAllowed = true
    M.refresh()
    timer:start()
  end
end)
sleepWatcher:start()

_G._thermals = {
  menubar = menubar,
  timer = timer,
  sleepWatcher = sleepWatcher,
}

M.refresh()
return M
