-- WildFPS - interface, events, auto-switching, benchmark runner, wizard
-- Original code. No network access, no writes at login, CVars change only on user action
-- (or on zone change when the player has switched auto-switching on, never in combat).

local ADDON_NAME, ns = ...
local FT = ns.FT
if ns.dup then return end
local UI = {}
FT.UI = UI

local GOLD = "|cffe6b422"
local WHITE = "|cffffffff"
local GREY = "|cffa0a0a0"
local GREEN = "|cff5fd35f"
local RED = "|cffff5a4a"
local ORANGE = "|cffffa040"
local R = "|r"

local function sound(kind)
    if not (PlaySound and SOUNDKIT) then return end
    local id = SOUNDKIT[kind]
    if id then pcall(PlaySound, id) end
end

local function fmt(v)
    if v == nil then return GREY .. "-" .. R end
    local n = tonumber(v)
    if n then
        if n == math.floor(n) then return tostring(math.floor(n)) end
        return string.format("%.2f", n)
    end
    return tostring(v)
end

-------------------------------------------------------------------------------
-- State
-------------------------------------------------------------------------------
function FT.Regenerate()
    local db = FT.db
    FT.hw = FT.DetectHardware()
    local refresh = tonumber(db.refresh) or FT.hw.refresh or 60
    FT.refresh = refresh
    local origQ = db.original and db.original.graphicsQuality
    FT.profiles, FT.baseLevel, FT.cap = FT.GenerateProfiles(FT.hw, { refresh = refresh, originalQuality = origQ }, db)
    if UI.Refresh then UI.Refresh() end
end

local function sitName(id)
    local s = FT.SIT_BY_ID[id]
    return s and s.name or tostring(id)
end

function FT.ApplySituation(id, reason)
    local profile = FT.profiles and FT.profiles[id]
    if not profile then return end
    if FT.applying then
        -- one apply at a time; remember a different request and run it afterwards
        if FT.applyingId ~= id then FT.queuedApply = { id = id, reason = reason } end
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        FT.pending = { id = id, reason = reason }
        FT.Log("In combat: " .. sitName(id) .. " will be applied when combat ends.", reason == "manual" and "user" or "detail")
        return
    end
    FT.applying = true
    FT.applyingId = id
    if FT.AdaptiveOnProfileApplied then FT.AdaptiveOnProfileApplied(id) end
    FT.ApplyValues(profile.values, profile.name, function(res)
        FT.applying = false
        FT.applyingId = nil
        if res.blocked then
            FT.pending = { id = id, reason = reason }
            FT.Log("In combat: " .. sitName(id) .. " queued until combat ends.", "detail")
            return
        end
        local db = FT.db
        local readback, adjusted = {}, {}
        for k in pairs(profile.values) do readback[k] = FT.GetCVar(k) end
        db.lastApply = { sit = id, level = profile.level, time = time and time() or 0, build = FT.BuildString(),
            ver = FT.VERSION, readback = readback, adjusted = adjusted }
        db.activeSituation = id
        if FT.AdaptiveOnProfileApplied then FT.AdaptiveOnProfileApplied(id, nil, true) end
        local adjustedNames, retriedNames = {}, {}
        for k in pairs(profile.values) do if not res.adjusted[k] then db.adjusted[k] = nil end end
        for k, a in pairs(res.adjusted) do
            adjusted[k] = a.got
            db.adjusted[k] = { req = a.req, got = a.got, build = FT.BuildString() }
            adjustedNames[#adjustedNames + 1] = k .. " " .. a.req .. "->" .. a.got
        end
        for k in pairs(res.retried or {}) do if not res.adjusted[k] then retriedNames[#retriedNames + 1] = k end end
        table.sort(adjustedNames); table.sort(retriedNames)
        local msg = string.format("Applied %s%s%s (level %d/10, cap %d, target %d FPS).", GOLD, profile.name, R, profile.level, profile.cap, profile.target)
        if #retriedNames > 0 then msg = msg .. " The client changed " .. #retriedNames .. " setting(s) after the preset; written again: " .. table.concat(retriedNames, ", ") .. "." end
        if #adjustedNames > 0 then msg = msg .. " The client kept its own value for: " .. table.concat(adjustedNames, ", ") .. "." end
        if #res.failed > 0 then msg = msg .. " Not accepted: " .. table.concat(res.failed, ", ") .. "." end
        FT.Log(msg, reason == "manual" and "user" or "detail")
        if reason == "auto" then
            FT.FlushSummary(string.format("%s profile on (level %d)", profile.name, profile.level))
        end
        sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        -- late check: the client sometimes finishes rewriting values a few seconds after a preset change
        FT.After(6, function()
            local d2 = FT.db
            if d2.activeSituation ~= id or FT.applying or (FT.adapt and FT.adapt.busy) then return end
            if InCombatLockdown and InCombatLockdown() then return end
            local exp = FT.ExpectedValues(id)
            if not exp then return end
            local fixed = {}
            for _, c in ipairs(FT.CVARS) do
                local want = exp[c.key]
                local live = FT.GetCVar(c.key)
                if want ~= nil and live ~= nil and not FT.Same(live, want) then
                    FT.SetCVar(c.key, want)
                    fixed[#fixed + 1] = c.key
                end
            end
            if #fixed > 0 then FT.Log("Late check: wrote " .. #fixed .. " setting(s) again that the client had changed after the apply: " .. table.concat(fixed, ", ") .. ".", "detail") end
        end)
        if UI.Refresh then UI.Refresh() end
        if FT.queuedApply then
            local q = FT.queuedApply
            FT.queuedApply = nil
            FT.ApplySituation(q.id, q.reason)
        end
    end)
end

function FT.WriteRaidSlot()
    if InCombatLockdown and InCombatLockdown() then FT.Print("Not in combat, please.") return end
    local p = FT.profiles and FT.profiles.raid
    if not p then return end
    local vals = FT.RaidSlotValues(p.values)
    local n = 0
    if vals.RAIDgraphicsQuality then FT.SetCVar("RAIDgraphicsQuality", vals.RAIDgraphicsQuality) end
    FT.After(0.3, function()
        for k, v in pairs(vals) do
            if k ~= "RAIDgraphicsQuality" and FT.SetCVar(k, v) then n = n + 1 end
        end
        FT.Print("Wrote the Raid profile into the game's Raid and Battleground graphics slot (" .. n .. " settings). Enable that slot in Options > Graphics for the game to use it.")
    end)
end

function FT.RestoreValues(values, label)
    if type(values) ~= "table" then return end
    local v = {}
    for _, c in ipairs(FT.CVARS) do if values[c.key] ~= nil then v[c.key] = values[c.key] end end
    FT.ApplyValues(v, label, function(res)
        if res.blocked then FT.Print("Not in combat, please.") return end
        FT.db.activeSituation = nil
        FT.db.lastApply = nil
        if FT.AdaptiveOnRestore then FT.AdaptiveOnRestore() end
        FT.Print("Restored " .. label .. ".")
        if UI.Refresh then UI.Refresh() end
    end)
end

-------------------------------------------------------------------------------
-- Auto-switching
-------------------------------------------------------------------------------
-- Zone events often arrive in pairs; coalesce them into one check.
function FT.ScheduleCheck(delay)
    if FT.checkQueued then return end
    FT.checkQueued = true
    FT.After(delay or 2, function()
        FT.checkQueued = false
        if FT.db then FT.CheckSituation() end
    end)
end

function FT.CheckSituation()
    FT.currentSituation = FT.DetectSituation()
    local db = FT.db
    if not db then return end
    if FT.applying then FT.ScheduleCheck(3); return end
    local needs = false
    if db.autoSwitch and db.original and not FT.pending then
        if FT.currentSituation ~= db.activeSituation then needs = true
        elseif db.lastApply and db.lastApply.ver ~= FT.VERSION then needs = true end   -- the addon was updated: refresh the profile once
    end
    if needs then
        FT.pendingAdaptSummary = FT.AdaptSummaryText and FT.AdaptSummaryText() or FT.pendingAdaptSummary
        FT.ApplySituation(FT.currentSituation, "auto")
    else
        FT.FlushSummary()
    end
    if UI.Refresh then UI.Refresh() end
end

-------------------------------------------------------------------------------
-- Benchmark runner
-------------------------------------------------------------------------------
local bench = CreateFrame("Frame")
bench:Hide()
FT.bench = { running = false }

function FT.StartBenchmark(seconds)
    local b = FT.bench
    if b.running then return end
    b.running = true
    b.duration = seconds or 30
    b.countdown = 3
    b.times = {}
    b.elapsed = 0
    b.sit = FT.DetectSituation()
    b.zone = (GetRealZoneText and GetRealZoneText()) or "?"
    b.combat = false
    bench:Show()
    FT.Print(string.format("Benchmark starts in 3 seconds and runs %d s. Play normally along a repeatable route.", b.duration))
end

function FT.StopBenchmark(cancelled)
    local b = FT.bench
    bench:Hide()
    if not b.running then return end
    b.running = false
    if cancelled then FT.Print("Benchmark cancelled.") if UI.Refresh then UI.Refresh() end return end
    local stats = FT.BenchStats(b.times)
    if not stats then FT.Print("Not enough frames recorded.") return end
    local profile = FT.profiles and FT.profiles[b.sit]
    local delta, advice = FT.Suggest(stats, profile)
    local run = {
        time = time and time() or 0, when = date and date("%Y-%m-%d %H:%M") or "",
        sit = b.sit, zone = b.zone, level = profile and profile.level, target = profile and profile.target,
        active = FT.db.activeSituation, combat = b.combat,
        avg = stats.avg, low1 = stats.low1, p50ms = stats.p50ms, p99ms = stats.p99ms, spreadms = stats.spreadms,
        frames = stats.frames, seconds = stats.seconds, delta = delta, advice = advice,
    }
    table.insert(FT.db.benchRuns, 1, run)
    while #FT.db.benchRuns > 30 do table.remove(FT.db.benchRuns) end
    FT.lastRun = run
    FT.Log(string.format("Benchmark (%s, %s): avg %.0f FPS, 1%% low %.0f, frame time %.1f ms median / %.1f ms p99. %s",
        sitName(b.sit), b.zone, stats.avg, stats.low1, stats.p50ms, stats.p99ms, advice), "detail")
    sound("READY_CHECK")
    if UI.Refresh then UI.Refresh() end
end

bench:SetScript("OnUpdate", function(self, elapsed)
    local b = FT.bench
    if b.countdown > 0 then
        b.countdown = b.countdown - elapsed
        return
    end
    b.times[#b.times + 1] = elapsed
    b.elapsed = b.elapsed + elapsed
    if InCombatLockdown and InCombatLockdown() then b.combat = true end
    if b.elapsed >= b.duration then FT.StopBenchmark(false) end
end)

function FT.AcceptSuggestion(run)
    run = run or FT.lastRun
    if not run or not run.delta or run.delta == 0 then return end
    local db = FT.db
    db.levelOffsets[run.sit] = (db.levelOffsets[run.sit] or 0) + run.delta
    run.delta = 0
    FT.Regenerate()
    FT.Print(sitName(run.sit) .. " is now level " .. FT.profiles[run.sit].level .. ". Press Apply (or let auto-switch apply it) to use it.")
end

-------------------------------------------------------------------------------
-- Widget helpers
-------------------------------------------------------------------------------
local BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
}
local INSET = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local function Text(parent, template, x, y, width, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y or 0)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH(justify or "LEFT")
    if fs.SetJustifyV then fs:SetJustifyV("TOP") end
    return fs
end

local function Button(parent, label, w, h, x, y, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h or 24)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetText(label)
    b:SetScript("OnClick", function(self) sound("IG_MAINMENU_OPTION") onClick(self) end)
    return b
end

local function Check(parent, label, x, y, onClick)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    c:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local t = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("LEFT", c, "RIGHT", 4, 0)
    t:SetText(label)
    c.label = t
    c:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
    return c
end

local function Panel(parent, x, y, w, h)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    f:SetSize(w, h)
    if f.SetBackdrop then
        f:SetBackdrop(INSET)
        f:SetBackdropColor(0.05, 0.04, 0.02, 0.85)
        f:SetBackdropBorderColor(0.75, 0.6, 0.25, 0.9)
    end
    return f
end

-- Scrollable text block. Returns textFontString, scrollFrame, contentFrame.
local function ScrollText(parent, template, x, y, w, h)
    local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    sf:SetSize(w, h)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(w - 4, h)
    sf:SetScrollChild(content)
    local fs = Text(content, template, 2, -2, w - 8)
    fs:SetSpacing(3)
    if sf.EnableMouseWheel then sf:EnableMouseWheel(true) end
    sf:SetScript("OnMouseWheel", function(self, delta)
        local cur = self:GetVerticalScroll() or 0
        local maxs = self:GetVerticalScrollRange() or 0
        local v = cur - delta * 40
        if v < 0 then v = 0 elseif v > maxs then v = maxs end
        self:SetVerticalScroll(v)
    end)
    return fs, sf, content
end

local function FitScroll(fs, content, minH)
    local h = fs.GetStringHeight and fs:GetStringHeight()
    if tonumber(h) then content:SetHeight(math.max(minH, h + 8)) end
end

local function GoldRule(parent, x, y, w)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    t:SetSize(w, 2)
    t:SetColorTexture(0.9, 0.72, 0.2, 0.7)
    return t
end

local function Slider(parent, cvar, x, y, onChange)
    local def = FT.CVAR_BY_KEY[cvar]
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(340, 40)
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local label = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", 0, 0)
    label:SetText(def.label)
    local value = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -10, 0)
    local s = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(320, 16)
    s:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -16)
    if s.SetBackdrop then
        s:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
            tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
    end
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(def.min, def.max)
    s:SetValueStep(def.step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor((v - def.min) / def.step + 0.5) * def.step + def.min
        value:SetText(fmt(v))
        if not self.silent and onChange then onChange(cvar, v) end
    end)
    holder.slider, holder.value = s, value
    function holder:Set(v)
        s.silent = true
        s:SetValue(tonumber(v) or def.min)
        value:SetText(fmt(v))
        s.silent = false
    end
    return holder
end

-- Cycles through situations; returns a button with :Get()
local function SituationPicker(parent, x, y, onChange)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(220, 24)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b.index = 1
    local function update() b:SetText("Situation: " .. FT.SITUATIONS[b.index].name .. "  >") end
    b:SetScript("OnClick", function()
        b.index = b.index % #FT.SITUATIONS + 1
        update()
        sound("IG_MAINMENU_OPTION")
        if onChange then onChange(FT.SITUATIONS[b.index].id) end
    end)
    function b:Get() return FT.SITUATIONS[b.index].id end
    function b:SetSit(id) local s = FT.SIT_BY_ID[id]; if s then b.index = s.index end; update() end
    update()
    return b
end

-------------------------------------------------------------------------------
-- Main window
-------------------------------------------------------------------------------
local TABS = { "Overview", "Profiles", "Tune", "Compare", "Benchmark", "Restore", "Effective", "Log", "Stutter" }

function UI.Build()
    if UI.frame then return UI.frame end
    local f = CreateFrame("Frame", "WFAdaptiveGraphicsMainFrame", UIParent, "BackdropTemplate")
    UI.frame = f
    f:SetSize(860, 580)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    if f.SetBackdrop then f:SetBackdrop(BACKDROP) end
    f:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "WFAdaptiveGraphicsMainFrame") end

    -- Title art: carved header, gold title, rune rules
    -- The carved emblem sits alone in the top centre; title and subtitle sit to its left and right,
    -- so text never overlaps the emblem at any UI scale.
    local header = f:CreateTexture(nil, "ARTWORK")
    header:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    header:SetSize(256, 64)
    header:SetPoint("TOP", f, "TOP", 0, 14)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 28, -20)
    title:SetWidth(262)
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    title:SetText(GOLD .. "WildFPS" .. R)
    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPRIGHT", f, "TOPRIGHT", -44, -20)
    sub:SetWidth(330)
    sub:SetJustifyH("RIGHT")
    sub:SetText(GREY .. "Graphics profiles and stutter detection for WoW Forever\nversion " .. FT.VERSION .. R)
    GoldRule(f, 24, -50, 812)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)

    -- Tabs
    UI.tabs, UI.pages = {}, {}
    for i, name in ipairs(TABS) do
        local t = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        t:SetSize(86, 24)
        t:SetPoint("TOPLEFT", f, "TOPLEFT", 26 + (i - 1) * 87, -58)
        t:SetText(name)
        t:SetScript("OnClick", function() sound("IG_CHARACTER_INFO_TAB") UI.ShowPage(i) end)
        UI.tabs[i] = t
        local page = CreateFrame("Frame", nil, f)
        page:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -90)
        page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 20)
        page:Hide()
        UI.pages[i] = page
    end
    GoldRule(f, 24, -86, 812)

    UI.BuildOverview(UI.pages[1])
    UI.BuildProfiles(UI.pages[2])
    UI.BuildTune(UI.pages[3])
    UI.BuildCompare(UI.pages[4])
    UI.BuildBenchmark(UI.pages[5])
    UI.BuildRestore(UI.pages[6])
    UI.BuildEffective(UI.pages[7])
    UI.BuildLog(UI.pages[8])
    UI.BuildStutter(UI.pages[9])
    UI.ShowPage(1)
    return f
end

function UI.ShowPage(i)
    UI.current = i
    for k, p in ipairs(UI.pages) do
        if k == i then p:Show() else p:Hide() end
        local fs = UI.tabs[k]:GetFontString()
        if fs then
            if k == i then fs:SetTextColor(1, 0.82, 0.1) else fs:SetTextColor(0.85, 0.85, 0.85) end
        end
    end
    UI.Refresh()
end

function UI.Toggle()
    UI.Build()
    if UI.frame:IsShown() then UI.frame:Hide() else UI.frame:Show(); UI.Refresh(); sound("IG_MAINMENU_OPEN") end
end

function UI.Refresh()
    if not UI.frame or not UI.frame:IsShown() then return end
    local i = UI.current or 1
    local fn = ({ UI.RefreshOverview, UI.RefreshProfiles, UI.RefreshTune, UI.RefreshCompare, UI.RefreshBenchmark, UI.RefreshRestore, UI.RefreshEffective, UI.RefreshLog, UI.RefreshStutter })[i]
    if fn then fn() end
end

-------------------------------------------------------------------------------
-- Overview
-------------------------------------------------------------------------------
-- Companion warnings, shortened to one line each (older scan files hold the long wording).
function FT.ShortWarning(text)
    local w = tostring(text or "")
    local name = w:match("^Virtual display adapter present:%s*(.-)%s*%(") or w:match("^Virtual display adapter:%s*(.-)%s*%(")
    if name then return "Virtual display adapter: " .. name .. " (may confuse refresh/screen detection)" end
    local mon = w:match("^Monitor '([^']+)' is driven by a virtual display adapter")
    if mon then return "Virtual display monitor: " .. mon .. " (may confuse refresh/screen detection)" end
    if w:find("Overwolf", 1, true) then return "Overwolf overlay running (can cost FPS)" end
    local prim = w:match("primary %((.-)%)%. Keep")
    if w:find("More than one monitor", 1, true) then return "Multiple monitors: frame targets use the primary" .. (prim and (" (" .. prim .. ")") or "") end
    if w:find("Game Mode is off", 1, true) then return "Windows Game Mode is off" end
    local ram = w:match("^Only (%d+) GB of RAM")
    if ram then return "Only " .. ram .. " GB of RAM: close other apps while playing" end
    if #w > 80 then w = w:sub(1, 77) .. "..." end
    return w
end

function FT.HardwareLines()
    local hw = FT.hw or {}
    local lines = {}
    local function add(k, v) lines[#lines + 1] = GOLD .. k .. ":" .. R .. "  " .. WHITE .. tostring(v) .. R end
    add("Graphics card", hw.gpu or "Unknown")
    add("Video memory", hw.vramGB and (hw.vramGB .. " GB" .. (hw.source and hw.source.vram and (" (" .. hw.source.vram .. ")") or "")) or "unknown (run the companion scan for an exact value)")
    if hw.driver then add("Driver", hw.driver) end
    add("Game resolution", (hw.width and hw.height) and (hw.width .. " x " .. hw.height) or "unknown")
    add("Refresh rate", (FT.refresh or "?") .. " Hz" .. (FT.db.refresh and " (set by you)" or (hw.source and hw.source.refresh and (" (" .. hw.source.refresh .. ")") or " (assumed; set it in the wizard)")))
    if hw.extMonitors then
        for i, m in ipairs(hw.extMonitors) do
            add("Monitor " .. i, (m.name or "?") .. "  " .. (m.width or "?") .. "x" .. (m.height or "?") .. " @ " .. (m.hz or "?") .. " Hz" .. (m.primary and "  (primary)" or ""))
        end
    elseif hw.monitors and #hw.monitors > 0 then
        add("Monitors", table.concat(hw.monitors, ", "))
    end
    if hw.cpu then add("Processor", hw.cpu) end
    if hw.ramGB then add("Memory", hw.ramGB .. " GB") end
    if hw.hdr ~= nil then add("Windows HDR", tostring(hw.hdr)) end
    if hw.hags ~= nil then add("GPU scheduling (HAGS)", hw.hags and "on" or "off") end
    if hw.gameMode ~= nil then add("Game Mode", hw.gameMode and "on" or "off") end
    add("Hardware tier", hw.tier and (hw.tier .. " of 5") or "unrecognised GPU (using your previous quality setting)")
    add("Base quality level", (FT.baseLevel or "?") .. " of 10")
    add("Frame cap", (FT.cap or "?") .. " FPS (3 below refresh)")
    add("Client build", FT.BuildString())
    if type(hw.warnings) == "table" and #hw.warnings > 0 then
        lines[#lines + 1] = ORANGE .. "Companion health check:" .. R
        local seen = {}
        for _, w in ipairs(hw.warnings) do
            local s = FT.ShortWarning(w)
            if not seen[s] then seen[s] = true; lines[#lines + 1] = ORANGE .. "  - " .. s .. R end
        end
    end
    if type(hw.lastBackup) == "table" then
        add("Config.wtf backup", tostring(hw.lastBackup.time or "?") .. "  (SHA-256 " .. string.sub(tostring(hw.lastBackup.sha256 or "?"), 1, 12) .. "...)")
    end
    if not hw.scanTime then
        lines[#lines + 1] = GREY .. "Tip: the optional companion scan adds exact VRAM, refresh rate, CPU, RAM and a PC health check." .. R
    else
        lines[#lines + 1] = GREY .. "Companion scan: " .. tostring(hw.scanTime) .. R
    end
    return lines
end

function UI.BuildOverview(p)
    local left = Panel(p, 0, 0, 470, 470)
    Text(left, "GameFontNormalLarge", 14, -12):SetText("Detected hardware")
    UI.hwText, UI.hwScroll, UI.hwContent = ScrollText(left, "GameFontHighlightSmall", 14, -40, 424, 414)
    local right = Panel(p, 482, 0, 330, 470)
    Text(right, "GameFontNormalLarge", 14, -12):SetText("Status")
    UI.statusText, UI.statusScroll, UI.statusContent = ScrollText(right, "GameFontHighlightSmall", 14, -40, 284, 176)
    UI.autoCheck = Check(right, "Auto-switch profile on zone change", 12, -222, function(on)
        FT.db.autoSwitch = on
        FT.Log("Auto-switching " .. (on and "on. Profiles change on zone or instance change, never in combat." or "off."), "user")
        if on then FT.CheckSituation() end
    end)
    UI.adaptCheck = Check(right, "Adaptive mode (fine-tune from live FPS)", 12, -250, function(on)
        if FT.SetAdaptive then FT.SetAdaptive(on) end
    end)
    Button(right, "Apply profile for this zone", 200, 26, 14, -284, function()
        FT.ApplySituation(FT.DetectSituation(), "manual")
    end)
    Button(right, "Run setup wizard", 200, 26, 14, -316, function() UI.ShowWizard() end)
    Button(right, "Re-scan hardware", 200, 26, 14, -348, function() FT.Regenerate(); FT.Log("Hardware re-scanned and profiles regenerated (nothing applied).", "user") end)
    UI.fpsCheck = Check(right, "Show FPS display on minimap", 12, -378, function(on)
        FT.db.fpsMinimap = FT.db.fpsMinimap or {}
        FT.db.fpsMinimap.hide = not on
        UI.UpdateMinimapFps()
    end)
    UI.driftText = Text(right, "GameFontHighlightSmall", 14, -408, 300)
end

function UI.RefreshOverview()
    UI.hwText:SetText(table.concat(FT.HardwareLines(), "\n"))
    FitScroll(UI.hwText, UI.hwContent, 414)
    local db = FT.db
    local cur = FT.DetectSituation()
    local lines = {
        GOLD .. "Current situation:" .. R .. "  " .. sitName(cur),
        GOLD .. "Active profile:" .. R .. "  " .. (db.activeSituation and sitName(db.activeSituation) or "none (your own settings)"),
    }
    if db.lastApply then
        lines[#lines + 1] = GOLD .. "Last applied:" .. R .. "  " .. (date and date("%Y-%m-%d %H:%M", db.lastApply.time) or "?")
    end
    if FT.pending then lines[#lines + 1] = ORANGE .. "Queued until combat ends: " .. sitName(FT.pending.id) .. R end
    lines[#lines + 1] = GOLD .. "Originals captured:" .. R .. "  " .. (db.original and ("yes, " .. (date and date("%Y-%m-%d %H:%M", db.originalTime or 0) or "")) or "no")
    if FT.AdaptiveStatusLine then lines[#lines + 1] = FT.AdaptiveStatusLine() end
    UI.statusText:SetText(table.concat(lines, "\n"))
    FitScroll(UI.statusText, UI.statusContent, 176)
    UI.autoCheck:SetChecked(db.autoSwitch and true or false)
    if UI.adaptCheck then UI.adaptCheck:SetChecked(db.adaptive and true or false) end
    if UI.fpsCheck then UI.fpsCheck:SetChecked(not (db.fpsMinimap and db.fpsMinimap.hide)) end
    local drift, buildChanged = FT.CheckDrift()
    if drift == nil then
        UI.driftText:SetText(GREY .. "Drift check: nothing applied yet." .. R)
    elseif #drift == 0 and not buildChanged then
        UI.driftText:SetText(GREEN .. "Drift check: live settings match what is expected for the active profile (including Adaptive's step)." .. R)
    else
        local names = {}
        for i = 1, math.min(#drift, 3) do names[#names + 1] = drift[i].key .. " " .. fmt(drift[i].now) .. " vs " .. fmt(drift[i].was) end
        local t = ORANGE .. "Drift: " .. #drift .. " setting(s) differ from what is expected" .. (#names > 0 and (" (" .. table.concat(names, ", ") .. (#drift > 3 and ", ..." or "") .. ")") or "") ..
            (buildChanged and "; the game build changed" or "") .. ". Compare shows them; re-apply from Profiles to set them again." .. R
        UI.driftText:SetText(t)
    end
end

-------------------------------------------------------------------------------
-- Profiles
-------------------------------------------------------------------------------
function UI.BuildProfiles(p)
    UI.profileRows = {}
    for i, sit in ipairs(FT.SITUATIONS) do
        local row = Panel(p, 0, -(i - 1) * 72, 812, 66)
        row.name = Text(row, "GameFontNormalLarge", 12, -8)
        row.meta = Text(row, "GameFontHighlightSmall", 230, -12, 300)
        row.desc = Text(row, "GameFontDisableSmall", 12, -32, 520)
        row.apply = Button(row, "Apply", 80, 24, 548, -20, function() FT.ApplySituation(sit.id, "manual") end)
        row.down = Button(row, "-", 30, 24, 634, -20, function()
            FT.db.levelOffsets[sit.id] = (FT.db.levelOffsets[sit.id] or 0) - 1; FT.Regenerate() end)
        row.up = Button(row, "+", 30, 24, 668, -20, function()
            FT.db.levelOffsets[sit.id] = (FT.db.levelOffsets[sit.id] or 0) + 1; FT.Regenerate() end)
        row.cmp = Button(row, "Compare", 96, 24, 704, -20, function()
            UI.cmpPicker:SetSit(sit.id); UI.ShowPage(4) end)
        UI.profileRows[i] = row
    end
    Button(p, "Write Raid profile to the game's Raid/BG slot", 320, 24, 0, -436, function() FT.WriteRaidSlot() end)
end

function UI.RefreshProfiles()
    for i, sit in ipairs(FT.SITUATIONS) do
        local row, pr = UI.profileRows[i], FT.profiles[sit.id]
        local active = FT.db.activeSituation == sit.id
        row.name:SetText((active and GREEN or GOLD) .. sit.name .. R .. (active and (GREEN .. "  (active)" .. R) or ""))
        local custom = FT.db.custom[sit.id] and "  +custom" or ""
        if sit.id == "screenshot" then
            row.meta:SetText(string.format("Level %d/10  -  cap %d FPS  -  no FPS target%s", pr.level, pr.cap, custom))
        else
            row.meta:SetText(string.format("Level %d/10  -  cap %d  -  target %d FPS%s", pr.level, pr.cap, pr.target, custom))
        end
        row.desc:SetText(sit.desc)
        if sit.id == "screenshot" then row.down:Disable(); row.up:Disable() else row.down:Enable(); row.up:Enable() end
    end
end

-------------------------------------------------------------------------------
-- Tune (sliders)
-------------------------------------------------------------------------------
local TUNE_KEYS = { "graphicsViewDistance", "graphicsEnvironmentDetail", "graphicsGroundClutter", "graphicsShadowQuality",
    "graphicsSSAO", "graphicsParticleDensity", "groundEffectDensity", "groundEffectDist", "terrainLodDist", "lodObjectCullSize" }

function UI.BuildTune(p)
    UI.tunePending = {}
    UI.tunePicker = SituationPicker(p, 0, 0, function() UI.tunePending = {}; UI.RefreshTune() end)
    Text(p, "GameFontHighlightSmall", 240, -6, 560):SetText(GREY .. "Fine-tune a situation. Save keeps your values on top of the generated profile." .. R)
    UI.sliders = {}
    for i, key in ipairs(TUNE_KEYS) do
        local col = (i - 1) % 2
        local rowi = math.floor((i - 1) / 2)
        UI.sliders[key] = Slider(p, key, col * 410, -40 - rowi * 56, function(k, v) UI.tunePending[k] = v end)
    end
    Button(p, "Save to situation", 150, 26, 0, -330, function()
        local id = UI.tunePicker:Get()
        FT.db.custom[id] = FT.db.custom[id] or {}
        for k, v in pairs(UI.tunePending) do FT.db.custom[id][k] = v end
        UI.tunePending = {}
        FT.Regenerate()
        FT.Print("Saved custom values for " .. sitName(id) .. ".")
    end)
    Button(p, "Save and apply now", 150, 26, 160, -330, function()
        local id = UI.tunePicker:Get()
        FT.db.custom[id] = FT.db.custom[id] or {}
        for k, v in pairs(UI.tunePending) do FT.db.custom[id][k] = v end
        UI.tunePending = {}
        FT.Regenerate()
        FT.ApplySituation(id, "manual")
    end)
    Button(p, "Clear custom values", 150, 26, 320, -330, function()
        local id = UI.tunePicker:Get()
        FT.db.custom[id] = nil
        UI.tunePending = {}
        FT.Regenerate()
        FT.Print("Cleared custom values for " .. sitName(id) .. ".")
    end)
    UI.tuneNote = Text(p, "GameFontHighlightSmall", 0, -370, 800)
end

function UI.RefreshTune()
    local id = UI.tunePicker:Get()
    local pr = FT.profiles[id]
    for key, s in pairs(UI.sliders) do s:Set(UI.tunePending[key] or pr.values[key]) end
    local adj = {}
    for k, a in pairs(FT.db.adjusted) do adj[#adj + 1] = k .. " (asked " .. a.req .. ", got " .. a.got .. ")" end
    table.sort(adj)
    UI.tuneNote:SetText(GREY .. "Level " .. pr.level .. "/10. Values the client adjusted earlier: " .. (#adj > 0 and table.concat(adj, ", ") or "none recorded") .. R)
end

-------------------------------------------------------------------------------
-- Compare
-------------------------------------------------------------------------------
function UI.BuildCompare(p)
    UI.cmpPicker = SituationPicker(p, 0, 0, function() UI.RefreshCompare() end)
    Button(p, "Refresh", 90, 24, 230, 0, function() UI.RefreshCompare() end)
    UI.cmpSummary = Text(p, "GameFontHighlightSmall", 330, -6, 480)
    local head = Panel(p, 0, -32, 812, 24)
    local hx = { 10, 262, 372, 482, 592 }
    UI.cmpX = hx
    local heads = { "Setting", "Live now", "Expected now", "Profile", "Your original" }
    for i = 1, 5 do Text(head, "GameFontNormalSmall", hx[i], -6):SetText(heads[i]) end
    local sf = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -60)
    sf:SetSize(786, 400)
    local content = CreateFrame("Frame", nil, sf)
    local CMP_ROW_H = 18
    content:SetSize(786, #FT.CVARS * CMP_ROW_H + 28)   -- all rows plus bottom padding
    UI.cmpContent = content
    sf:SetScrollChild(content)
    UI.cmpRows = {}
    for i = 1, #FT.CVARS do
        local y = -(i - 1) * CMP_ROW_H
        local row = {}
        for c = 1, 5 do row[c] = Text(content, "GameFontHighlightSmall", hx[c], y, (c == 1) and 250 or 104) end
        UI.cmpRows[i] = row
    end
end

function UI.RefreshCompare()
    local id = UI.cmpPicker:Get()
    local active = FT.db.activeSituation == id
    local expected = active and FT.ExpectedValues(id) or nil
    local rows = FT.Diff(FT.profiles[id], FT.db.original, expected)
    local drift = 0
    for i, r in ipairs(rows) do
        local row = UI.cmpRows[i]
        row[1]:SetText(r.label .. GREY .. "  " .. r.key .. R)
        local color = r.drift and ORANGE or GREEN
        if r.expected == nil then color = WHITE end
        row[2]:SetText(color .. fmt(r.live) .. R)
        local expDiffers = r.profile ~= nil and r.expected ~= nil and not FT.Same(r.expected, r.profile)
        row[3]:SetText((expDiffers and GOLD or "") .. fmt(r.expected) .. (expDiffers and R or ""))
        row[4]:SetText(fmt(r.profile))
        row[5]:SetText(GREY .. fmt(r.original) .. R)
        if r.drift then drift = drift + 1 end
    end
    local st = FT.adapt
    local stepNote = (active and st and st.sit == id and (st.depth or 0) > 0) and (" Adaptive step " .. st.depth .. "/" .. FT.ADAPT.maxDepth .. " is included in Expected (gold = differs from the profile).") or ""
    if active then
        UI.cmpSummary:SetText(drift == 0 and (GREEN .. "Live settings match what is expected for " .. sitName(id) .. "." .. R .. stepNote)
            or (ORANGE .. drift .. " setting(s) differ from what is expected for " .. sitName(id) .. " (orange)." .. R .. stepNote))
    else
        UI.cmpSummary:SetText(GREY .. sitName(id) .. " is not the active profile. " .. R .. (drift == 0 and (GREEN .. "Live settings match it.") or (ORANGE .. drift .. " setting(s) differ from it (orange).")) .. R)
    end
end

-------------------------------------------------------------------------------
-- Benchmark
-------------------------------------------------------------------------------
function UI.BuildBenchmark(p)
    Text(p, "GameFontHighlightSmall", 0, 0, 800):SetText(
        "Run the same route each time. The run measures every frame, then compares the result with the target for the zone's situation and suggests a step up or down.")
    Button(p, "Start 30 s", 110, 26, 0, -30, function() FT.StartBenchmark(30) end)
    Button(p, "Start 60 s", 110, 26, 120, -30, function() FT.StartBenchmark(60) end)
    Button(p, "Cancel", 90, 26, 240, -30, function() FT.StopBenchmark(true) end)
    UI.benchStatus = Text(p, "GameFontHighlight", 350, -36, 460)
    local res = Panel(p, 0, -66, 812, 120)
    UI.benchResult = Text(res, "GameFontHighlight", 12, -10, 790)
    UI.benchResult:SetSpacing(3)
    UI.benchAccept = Button(p, "Accept suggestion", 160, 26, 0, -194, function() FT.AcceptSuggestion(); UI.RefreshBenchmark() end)
    UI.benchApply = Button(p, "Apply this situation now", 190, 26, 170, -194, function()
        if FT.lastRun then FT.ApplySituation(FT.lastRun.sit, "manual") end end)
    Text(p, "GameFontNormal", 0, -232):SetText("Recent runs")
    UI.benchHistory, UI.benchScroll, UI.benchContent = ScrollText(p, "GameFontHighlightSmall", 0, -252, 786, 164)
    UI.benchHistory:SetSpacing(2)
    UI.gpuLogText = Text(p, "GameFontHighlightSmall", 0, -430, 812)
end

function UI.RefreshBenchmark()
    local b = FT.bench
    UI.benchStatus:SetText(b.running and (ORANGE .. "Running in " .. sitName(b.sit) .. "..." .. R) or (GREY .. "Idle. Current situation: " .. sitName(FT.DetectSituation()) .. R))
    local run = FT.lastRun or FT.db.benchRuns[1]
    if run then
        local warn = (run.active ~= run.sit) and (ORANGE .. "\nNote: the " .. sitName(run.sit) .. " profile was not active during this run." .. R) or ""
        UI.benchResult:SetText(string.format("%s%s%s in %s  (%s)\nAverage %s%.0f FPS%s   1%% low %.0f FPS   Frame time %.1f ms median, %.1f ms p99 (spread %.1f ms)   %d frames\n%s%s",
            GOLD, sitName(run.sit), R, run.zone or "?", run.when or "", WHITE, run.avg, R, run.low1, run.p50ms, run.p99ms, run.spreadms, run.frames, run.advice or "", warn))
        if run.delta and run.delta ~= 0 then UI.benchAccept:Enable() else UI.benchAccept:Disable() end
    else
        UI.benchResult:SetText(GREY .. "No runs yet." .. R)
        UI.benchAccept:Disable()
    end
    local lines = {}
    for i = 1, math.min(10, #FT.db.benchRuns) do
        local r = FT.db.benchRuns[i]
        lines[#lines + 1] = string.format("%s  %-18s L%s  avg %.0f  1%%low %.0f  p99 %.1f ms  %s", r.when or "", sitName(r.sit), tostring(r.level or "?"), r.avg, r.low1, r.p99ms, r.zone or "")
    end
    UI.benchHistory:SetText(#lines > 0 and table.concat(lines, "\n") or "")
    FitScroll(UI.benchHistory, UI.benchContent, 164)
    local g = FT.hw and FT.hw.gpuLog
    if type(g) == "table" then
        UI.gpuLogText:SetText(GOLD .. "Companion GPU log" .. R .. string.format(" (%s, %s s): GPU %s%% avg / %s%% max, %s C max, VRAM %s MB max",
            tostring(g.time or "?"), tostring(g.seconds or "?"), tostring(g.utilAvg or "?"), tostring(g.utilMax or "?"), tostring(g.tempMax or "?"), tostring(g.vramMaxMB or "?")))
    else
        UI.gpuLogText:SetText(GREY .. "GPU temperature and VRAM logging is available through the optional companion (NVIDIA)." .. R)
    end
end

-------------------------------------------------------------------------------
-- Restore
-------------------------------------------------------------------------------
function UI.BuildRestore(p)
    local top = Panel(p, 0, 0, 812, 110)
    Text(top, "GameFontNormalLarge", 12, -10):SetText("Your original settings")
    UI.origText = Text(top, "GameFontHighlightSmall", 12, -36, 560)
    Button(top, "Restore originals", 160, 26, 630, -40, function() StaticPopup_Show("WFADAPTIVEGRAPHICS_RESTORE") end)
    Text(p, "GameFontNormalLarge", 0, -126):SetText("Snapshots")
    Button(p, "Take snapshot of current settings", 240, 26, 0, -150, function()
        FT.TakeSnapshot(); FT.Print("Snapshot saved."); UI.RefreshRestore() end)
    UI.snapRows = {}
    for i = 1, 5 do
        local row = Panel(p, 0, -184 - (i - 1) * 40, 812, 36)
        row.text = Text(row, "GameFontHighlightSmall", 12, -12, 560)
        row.btn = Button(row, "Restore", 90, 24, 700, -6, function()
            local s = FT.db.snapshots[i]; if s then FT.RestoreValues(s.values, s.name) end end)
        UI.snapRows[i] = row
    end
    Button(p, "Forget benchmark refinements", 220, 24, 0, -392, function()
        FT.db.levelOffsets = {}; FT.Regenerate(); FT.Print("Benchmark step adjustments cleared.") end)
end

function UI.RefreshRestore()
    local db = FT.db
    if db.original then
        local n = 0
        for _ in pairs(db.original) do n = n + 1 end
        UI.origText:SetText(string.format("Captured %s on build %s before WildFPS changed anything (%d settings).\nRestoring puts every managed setting back to these values.",
            date and date("%Y-%m-%d %H:%M", db.originalTime or 0) or "?", tostring(db.originalBuild), n))
    else
        UI.origText:SetText("Not captured yet.")
    end
    for i = 1, 5 do
        local s, row = db.snapshots[i], UI.snapRows[i]
        if s then
            row.text:SetText(s.name .. GREY .. "  " .. (date and date("%Y-%m-%d %H:%M", s.time or 0) or "") .. R); row.btn:Enable(); row:Show()
        else
            row.text:SetText(GREY .. "empty" .. R); row.btn:Disable()
        end
    end
end

-------------------------------------------------------------------------------
-- Effective values reader
-------------------------------------------------------------------------------
local AA_NAMES = { ["0"] = "Off", ["1"] = "FXAA Low", ["2"] = "FXAA High", ["3"] = "CMAA", ["4"] = "CMAA2" }
local AF_NAMES = { ["0"] = "Bilinear", ["1"] = "Trilinear", ["2"] = "2x", ["3"] = "4x", ["4"] = "8x", ["5"] = "16x" }
local LL_NAMES = { ["0"] = "Auto-detect", ["1"] = "None", ["2"] = "Built-in", ["3"] = "NVIDIA Reflex", ["4"] = "Reflex + Boost", ["5"] = "Intel XeLL" }

function UI.BuildEffective(p)
    Button(p, "Read values now", 150, 26, 0, 0, function() UI.RefreshEffective() end)
    Text(p, "GameFontHighlightSmall", 160, -6, 640):SetText(GREY .. "What the client is actually using right now, read live from the game." .. R)
    local box = Panel(p, 0, -36, 812, 430)
    UI.effText, UI.effScroll, UI.effContent = ScrollText(box, "GameFontHighlight", 14, -12, 756, 404)
end

function UI.RefreshEffective()
    local g = FT.GetCVar
    local function int(v) local n = tonumber(v); return n and tostring(math.floor(n + 0.5)) or tostring(v) end
    local lines = {}
    local function add(k, v) lines[#lines + 1] = GOLD .. k .. R .. "  " .. WHITE .. tostring(v) .. R end
    local rs = tonumber(g("RenderScale"))
    add("Render scale", rs and string.format("%d%%", math.floor(rs * 100 + 0.5)) .. GREY .. "  (this client caps it at 100%)" .. R or "?")
    add("Anti-aliasing", (AA_NAMES[int(g("ffxAntiAliasingMode"))] or tostring(g("ffxAntiAliasingMode"))) .. "   CMAA2 quality " .. tostring(g("CMAA2Quality")) .. "   MSAA " .. tostring(g("MSAAQuality")))
    add("Texture filtering", AF_NAMES[int(g("textureFilteringMode"))] or tostring(g("textureFilteringMode")))
    add("Frame cap", (g("useMaxFPS") == "1" and "on, " or "off, ") .. tostring(g("maxFPS")) .. " FPS   background " .. tostring(g("maxFPSBk")))
    add("Auto-degrade (target FPS)", (g("useTargetFPS") == "1" and ("on at " .. tostring(g("targetFPS"))) or "off"))
    add("Vertical sync", (tonumber(g("vsync")) == 1) and "on" or "off")
    add("Low latency mode", LL_NAMES[int(g("LowLatencyMode"))] or tostring(g("LowLatencyMode")))
    add("HDR output", g("HDROutput") == "1" and "on" or "off")
    add("Graphics API", tostring(g("gxApi")))
    local w, h = nil, nil
    if C_VideoOptions and C_VideoOptions.GetCurrentGameWindowSize then
        local ok, v = pcall(C_VideoOptions.GetCurrentGameWindowSize)
        if ok and type(v) == "table" then w, h = v.x, v.y end
    end
    add("Window size", (w and h) and (math.floor(w) .. " x " .. math.floor(h)) or "unknown")
    add("Base preset", "level " .. (tonumber(g("graphicsQuality")) and (tonumber(g("graphicsQuality")) + 1) or "?") .. " of 10")
    lines[#lines + 1] = " "
    local adj = {}
    for k, a in pairs(FT.db.adjusted) do adj[#adj + 1] = "  " .. k .. ": asked " .. a.req .. ", client used " .. a.got end
    table.sort(adj)
    lines[#lines + 1] = GOLD .. "Values the client adjusted after an apply:" .. R
    lines[#lines + 1] = (#adj > 0) and table.concat(adj, "\n") or (GREY .. "  none recorded" .. R)
    lines[#lines + 1] = GREY .. "Never requested: refraction (ignored by this client) and RenderScale above 100% (capped)." .. R
    UI.effText:SetText(table.concat(lines, "\n"))
    FitScroll(UI.effText, UI.effContent, 404)
end

-------------------------------------------------------------------------------
-- Log
-------------------------------------------------------------------------------
local LEVEL_NEXT = { off = "summary", summary = "verbose", verbose = "off" }
local LEVEL_NAME = { off = "Off", summary = "Summary", verbose = "Verbose" }

function UI.BuildLog(p)
    local top = Panel(p, 0, 0, 812, 104)
    UI.logTabCheck = Check(top, "Send detailed log to an \"Adaptive\" chat tab", 12, -8, function(on)
        if on then
            FT.db.logTab = true
            FT.RecreateLogTab()
        else
            FT.SetLogTabDisabledForChar(true)
            FT.logFrame = nil; FT.logTabState = "disabled"
            FT.Log("Log tab turned off for this character (panel log only). Close the Adaptive tab itself if you want it gone.", "user")
            UI.RefreshLog()
        end
    end)
    Button(top, "Recreate log tab", 170, 24, 560, -10, function() FT.RecreateLogTab() end)
    UI.noticeBtn = Button(top, "Chat notices: Summary", 210, 24, 14, -42, function()
        FT.db.chatLevel = LEVEL_NEXT[FT.db.chatLevel or "summary"] or "summary"
        UI.RefreshLog()
    end)
    Button(top, "Reset Adaptive learning", 190, 24, 234, -42, function() FT.AdaptResetLearning() end)
    Button(top, "Clear log", 110, 24, 434, -42, function() FT.db.log = {}; UI.RefreshLog() end)
    UI.logStatus = Text(top, "GameFontHighlightSmall", 14, -76, 780)
    local sf = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -112)
    sf:SetSize(786, 348)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(770, 348)
    sf:SetScrollChild(content)
    UI.logContent = content
    UI.logText = Text(content, "GameFontHighlightSmall", 4, -2, 760)
    UI.logText:SetSpacing(2)
end

function UI.RefreshLog()
    if not UI.logText then return end
    local db = FT.db
    UI.logTabCheck:SetChecked((db.logTab and not FT.LogTabDisabledForChar()) and true or false)
    UI.noticeBtn:SetText("Chat notices: " .. (LEVEL_NAME[db.chatLevel or "summary"] or "Summary"))
    local lvl = db.chatLevel or "summary"
    UI.logStatus:SetText(GREY .. FT.LogTabStatus() .. ".  Main chat: " .. ({ off = "only direct answers", summary = "one summary line per zone change", verbose = "everything" })[lvl] .. "." .. R)
    local lines, log = {}, db.log or {}
    for i = #log, 1, -1 do
        local e = log[i]
        lines[#lines + 1] = GREY .. (date and date("%H:%M:%S", e.t) or "") .. R .. "  " .. e.m
    end
    UI.logText:SetText(#lines > 0 and table.concat(lines, "\n") or (GREY .. "Nothing logged yet." .. R))
    local h = UI.logText.GetStringHeight and UI.logText:GetStringHeight()
    if tonumber(h) then UI.logContent:SetHeight(math.max(348, h + 8)) end
end

-------------------------------------------------------------------------------
-- First-run wizard
-------------------------------------------------------------------------------
local WIZ_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = false, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
}

-- Title text sits in the top bar, left of the gold emblem, never on top of it.
local function WizardTitle(w)
    local header = w:CreateTexture(nil, "ARTWORK")
    header:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    header:SetSize(256, 64); header:SetPoint("TOP", w, "TOP", 0, 14)
    local title = w:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", w, "TOPLEFT", 28, -18)
    title:SetWidth(210); title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    title:SetText(GOLD .. "Adaptive Graphics Setup" .. R)
end

function UI.ShowWizard()
    if not UI.wizard then
        local w = CreateFrame("Frame", "WFAdaptiveGraphicsWizard", UIParent, "BackdropTemplate")
        UI.wizard = w
        w:SetSize(680, 560)
        w:SetPoint("CENTER")
        w:SetFrameStrata("FULLSCREEN_DIALOG")
        if w.SetToplevel then w:SetToplevel(true) end
        if w.SetFrameLevel then w:SetFrameLevel(200) end
        w:SetMovable(true); w:EnableMouse(true); w:RegisterForDrag("LeftButton")
        w:SetScript("OnDragStart", w.StartMoving); w:SetScript("OnDragStop", w.StopMovingOrSizing)
        if w.SetBackdrop then
            w:SetBackdrop(WIZ_BACKDROP)
            if w.SetBackdropColor then w:SetBackdropColor(0.05, 0.04, 0.03, 1) end   -- fully opaque
        end
        if UISpecialFrames then table.insert(UISpecialFrames, "WFAdaptiveGraphicsWizard") end
        WizardTitle(w)
        -- The main window's contents are hidden while the wizard is open.
        w:SetScript("OnShow", function()
            if UI.frame then UI.frame:SetAlpha(0) end
            if UI.frame and UI.frame.EnableMouse then UI.frame:EnableMouse(false) end
        end)
        w:SetScript("OnHide", function()
            if UI.frame then UI.frame:SetAlpha(1) end
            if UI.frame and UI.frame.EnableMouse then UI.frame:EnableMouse(true) end
        end)

        w.step = Text(w, "GameFontNormalLarge", 28, -46)

        -- Fixed footer: a thin gold rule, the page controls, then Back / Next.
        local rule = w:CreateTexture(nil, "ARTWORK")
        rule:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 24, 124)
        rule:SetSize(632, 2)
        rule:SetColorTexture(0.9, 0.72, 0.2, 0.7)

        -- Scroll area for the page text, ending above the footer.
        w.body, w.scroll, w.content = ScrollText(w, "GameFontHighlightSmall", 28, -76, 596, 352)

        w.hzLabel = Text(w, "GameFontNormal", 28, 0)
        w.hzLabel:ClearAllPoints()
        w.hzLabel:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 28, 84)
        w.hzLabel:SetText("Primary display refresh rate (Hz):")
        w.hz = CreateFrame("EditBox", nil, w, "InputBoxTemplate")
        w.hz:SetSize(60, 22); w.hz:SetPoint("LEFT", w.hzLabel, "RIGHT", 12, 0)
        w.hz:SetAutoFocus(false); w.hz:SetNumeric(true); w.hz:SetMaxLetters(3)
        w.hzHint = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        w.hzHint:SetPoint("LEFT", w.hz, "RIGHT", 10, 0)
        w.hzHint:SetText(GREY .. "Sets the frame cap (refresh - 3). Change it if it is wrong." .. R)

        w.auto = Check(w, "Auto-switch by zone (never in combat)", 24, 0, function(on) FT.db.autoSwitch = on end)
        w.auto:ClearAllPoints()
        w.auto:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 24, 92)
        w.applyNow = Button(w, "Apply profile for this zone now", 230, 26, 0, 0, function() FT.ApplySituation(FT.DetectSituation(), "manual") end)
        w.applyNow:ClearAllPoints()
        w.applyNow:SetPoint("BOTTOM", w, "BOTTOM", 0, 26)

        w.back = Button(w, "Back", 90, 26, 0, 0, function() UI.WizardPage(w.page - 1) end)
        w.back:ClearAllPoints()
        w.back:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 26, 26)
        w.next = Button(w, "Next", 110, 26, 0, 0, function()
            if w.page == 1 then
                local v = tonumber(w.hz:GetText())
                if v and v >= 30 and v <= 500 then FT.db.refresh = v end
                FT.Regenerate()
            end
            if w.page == 3 then
                FT.db.wizardDone = true
                w:Hide()
                FT.Print("Setup complete. Type /adaptive any time.")
                return
            end
            UI.WizardPage(w.page + 1)
        end)
        w.next:ClearAllPoints()
        w.next:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -26, 26)
        local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -6, -6)
    end
    UI.wizard:Show()
    UI.WizardPage(1)
end

function UI.WizardPage(n)
    local w = UI.wizard
    if n < 1 then n = 1 end
    w.page = n
    w.hzLabel:Hide(); w.hz:Hide(); w.hzHint:Hide(); w.auto:Hide(); w.applyNow:Hide()
    if n == 1 then w.back:Disable() else w.back:Enable() end
    w.next:SetText(n == 3 and "Finish" or "Next")
    if n == 1 then
        w.step:SetText("1. Your system")
        w.body:SetText("WildFPS read this from the game" .. ((FT.hw and FT.hw.scanTime) and " and the companion scan" or "") .. ". " .. (FT.db.activeSituation and ("It applied the " .. sitName(FT.db.activeSituation) .. " profile automatically after saving your original settings (Restore tab puts them back).") or "Your original settings are saved; a profile is applied automatically when you enter the world.") .. "\n\n" .. table.concat(FT.HardwareLines(), "\n"))
        w.hzLabel:Show(); w.hz:Show(); w.hzHint:Show()
        w.hz:SetText(tostring(math.floor(FT.refresh or 60)))
    elseif n == 2 then
        w.step:SetText("2. Your situation profiles")
        local lines = { "Each profile pushes visuals as high as your hardware allows while holding a smooth frame rate. Heavier situations trade a little detail for steadier frames.\n" }
        for _, sit in ipairs(FT.SITUATIONS) do
            local pr = FT.profiles[sit.id]
            lines[#lines + 1] = string.format("%s%s%s  -  level %d/10%s", GOLD, sit.name, R, pr.level, sit.id == "screenshot" and "" or ("  -  target " .. pr.target .. " FPS"))
            lines[#lines + 1] = GREY .. "   " .. sit.desc .. R
        end
        w.body:SetText(table.concat(lines, "\n"))
    else
        w.step:SetText("3. Finish")
        w.body:SetText("Your original settings were saved before anything changed; restore them any time from the Restore tab.\n\n" ..
            "With auto-switching on, the profile for your current zone is applied automatically, never during combat. You can change that with the checkbox below.\n\n" ..
            "Use the Benchmark tab to refine a profile: run it in a typical spot and accept the suggested step up or down.")
        w.auto:Show(); w.auto:SetChecked(FT.db.autoSwitch and true or false)
        w.applyNow:Show()
    end
    FitScroll(w.body, w.content, 352)
    if w.scroll.SetVerticalScroll then w.scroll:SetVerticalScroll(0) end
end

-------------------------------------------------------------------------------
-- Stutter tab (stutter detection and reports, merged from StutterAlert)
-------------------------------------------------------------------------------
function UI.BuildStutter(p)
    local top = Panel(p, 0, 0, 812, 110)
    Text(top, "GameFontNormalLarge", 12, -10):SetText("Stutter and performance report")
    UI.stutterInfo = Text(top, "GameFontHighlightSmall", 12, -38, 470)
    UI.stutterInfo:SetText(GREY .. "Stutter detection is built into WildFPS. The full report has tabs for overview, recent hitches, addons, game causes, sessions, incidents, costs and a share report." .. R)
    Button(top, "Open full stutter report", 190, 26, 500, -14, function()
        if ns.Overlay and ns.Overlay.ShowExport then ns.Overlay:ShowExport() end
    end)
    Button(top, "Stutter settings (menu)", 190, 26, 500, -44, function()
        if ns.Overlay and ns.Overlay.OpenMenu then ns.Overlay:OpenMenu(UI.frame) end
    end)
    Button(top, "Clear stutter history", 190, 26, 500, -74, function()
        if ns.Overlay and ns.Overlay.ClearHistory then ns.Overlay:ClearHistory() end
        UI.RefreshStutter()
    end)
    local box = Panel(p, 0, -120, 812, 350)
    UI.stutterText, UI.stutterScroll, UI.stutterContent = ScrollText(box, "GameFontHighlightSmall", 14, -12, 756, 326)
end

function UI.RefreshStutter()
    if not UI.stutterText then return end
    local DB = ns.DB
    local lines = {}
    if not (DB and DB.data) then
        lines[#lines + 1] = GREY .. "Stutter detection is not ready yet." .. R
        UI.stutterText:SetText(table.concat(lines, "\n"))
        FitScroll(UI.stutterText, UI.stutterContent, 326)
        return
    end
    local s = DB.settings or {}
    local t = DB.data.totals or {}
    local function add(k, v) lines[#lines + 1] = GOLD .. k .. ":" .. R .. "  " .. WHITE .. tostring(v) .. R end
    add("Stutter monitoring", s.monitoring == false and "off (use /sa on to start)" or "on")
    local secs = tonumber(t.monitoredSec) or 0
    add("Time monitored", (ns.FormatDuration and ns.FormatDuration(secs)) or (math.floor(secs + 0.5) .. " s"))
    add("Hitches recorded", tostring((t.all or 0)))
    add("Caused by addons", tostring((t.addon or 0)))
    add("Caused by the game", tostring((t.game or 0)))
    lines[#lines + 1] = " "
    lines[#lines + 1] = GOLD .. "Top stutter sources:" .. R
    local top = (DB.GetTopSources and DB:GetTopSources(8)) or {}
    if #top == 0 then
        lines[#lines + 1] = GREY .. "  none recorded yet" .. R
    else
        for _, e in ipairs(top) do
            local name = (ns.AddonTitle and ns.AddonTitle(e.name)) or e.name
            lines[#lines + 1] = "  " .. WHITE .. tostring(name) .. R .. "   " .. tostring(e.hitches) .. " hitches, worst " .. tostring(math.floor((e.peakMs or 0) + 0.5)) .. " ms"
        end
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = GOLD .. "Recent hitches:" .. R
    local recent = (DB.GetRecentHitches and DB:GetRecentHitches(8)) or {}
    if #recent == 0 then
        lines[#lines + 1] = GREY .. "  none recorded yet" .. R
    else
        for _, r in ipairs(recent) do
            local who
            if r.isAddon then
                who = (r.culprit and ns.CulpritLabel and ns.CulpritLabel(r)) or (r.culprit and (ns.AddonTitle and ns.AddonTitle(r.culprit) or r.culprit)) or "Unknown"
            else
                local k = r.causeKey or "HEADLINE_ENGINE"
                who = (ns.L and ns.L[k]) or k
            end
            local when = (date and date("%H:%M:%S", r.t or 0)) or tostring(r.t or "")
            lines[#lines + 1] = "  " .. GREY .. tostring(when) .. R .. "   " .. tostring(math.floor((r.ms or 0) + 0.5)) .. " ms   " .. WHITE .. tostring(who) .. R
        end
    end
    UI.stutterText:SetText(table.concat(lines, "\n"))
    FitScroll(UI.stutterText, UI.stutterContent, 326)
end

-------------------------------------------------------------------------------
-- Minimap button
-------------------------------------------------------------------------------
function UI.BuildMinimapButton()
    if UI.mini or not Minimap then return end
    local b = CreateFrame("Button", "WFAdaptiveGraphicsMinimapButton", Minimap)
    UI.mini = b
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton")
    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\Trade_Engineering")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local function place()
        local a = math.rad(FT.db.minimap.angle or 215)
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
    end
    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then UI.ShowWizard() else UI.Toggle() end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            px, py = px / scale, py / scale
            FT.db.minimap.angle = math.deg(math.atan2(py - my, px - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("WildFPS")
        GameTooltip:AddLine("Left-click: open   Right-click: setup wizard   Drag: move", 1, 1, 1)
        GameTooltip:AddLine("The FPS display on the minimap can also be dragged.", 0.8, 0.8, 0.8)
        if FT.db.activeSituation then GameTooltip:AddLine("Active: " .. sitName(FT.db.activeSituation), 0.4, 1, 0.4) end
        if FT.AdaptiveStatusLine then
            for line in (FT.AdaptiveStatusLine():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "\n"):gmatch("([^\n]*)\n") do
                if line ~= "" then GameTooltip:AddLine(line, 0.8, 0.8, 0.8) end
            end
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    place()
    if FT.db.minimap.hide then b:Hide() end
end

-------------------------------------------------------------------------------
-- Movable FPS display on the minimap
-------------------------------------------------------------------------------
local FPS_UPDATE = 0.5

local function placeMinimapFps()
    local f = UI.fpsFrame
    local p = FT.db and FT.db.fpsMinimap or {}
    f:ClearAllPoints()
    if p.point and p.relativePoint then
        f:SetPoint(p.point, UIParent, p.relativePoint, p.x or 0, p.y or 0)
    elseif Minimap then
        f:SetPoint("TOP", Minimap, "TOP", 0, 6)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -20)
    end
end

local function refreshMinimapFps()
    local f = UI.fpsFrame
    local p = FT.db and FT.db.fpsMinimap
    if not (f and p) then return end
    local show = not p.hide and (not Minimap or Minimap:IsVisible())
    if show ~= f:IsShown() then if show then f:Show() else f:Hide() end end
    if show then
        local fps = math.floor((GetFramerate and GetFramerate() or 0) + 0.5)
        f.text:SetText(fps .. " FPS")
    end
end

function UI.BuildMinimapFps()
    if UI.fpsFrame or not UIParent then return end
    local db = FT.db or {}
    db.fpsMinimap = db.fpsMinimap or {}
    local f = CreateFrame("Frame", "WildFPSMinimapFps", UIParent)
    UI.fpsFrame = f
    f:SetSize(64, 20)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(20)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.55)
    local border = f:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT")
    border:SetPoint("BOTTOMRIGHT")
    border:SetColorTexture(0.75, 0.6, 0.25, 0.8)
    border:SetDrawLayer("BORDER", -1)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetPoint("CENTER", 0, 0)
    f.text:SetText("0 FPS")
    f:SetScript("OnDragStart", function(self)
        self:StartMoving()
        self.wasDragging = true
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local left, bottom = self:GetLeft(), self:GetBottom()
        local p = FT.db and FT.db.fpsMinimap
        if p and left and bottom then
            p.point, p.relativePoint, p.x, p.y = "BOTTOMLEFT", "BOTTOMLEFT", left, bottom
        end
    end)
    f:SetScript("OnMouseUp", function(self, button)
        if self.wasDragging then self.wasDragging = nil; return end
        if button == "LeftButton" then UI.Toggle() end
    end)
    f:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("WildFPS FPS", 1, 0.82, 0.1)
        local fps = math.floor((GetFramerate and GetFramerate() or 0) + 0.5)
        GameTooltip:AddLine("Current: " .. fps .. " FPS", 1, 1, 1)
        GameTooltip:AddLine("Drag to move. Left-click: open WildFPS.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    placeMinimapFps()
    local acc = 0
    local driver = CreateFrame("Frame")
    UI.fpsDriver = driver
    driver:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + (elapsed or 0)
        if acc < FPS_UPDATE then return end
        acc = 0
        refreshMinimapFps()
    end)
end

function UI.UpdateMinimapFps()
    if not FT.db then return end
    FT.db.fpsMinimap = FT.db.fpsMinimap or {}
    if not UI.fpsFrame then UI.BuildMinimapFps() end
    if not UI.fpsFrame then return end
    placeMinimapFps()
    refreshMinimapFps()
    if UI.fpsDriver then UI.fpsDriver:Show() end
end

-------------------------------------------------------------------------------
-- Popups, slash command, events
-------------------------------------------------------------------------------
if StaticPopupDialogs then
    StaticPopupDialogs["WFADAPTIVEGRAPHICS_RESTORE"] = {
        text = "Restore the graphics settings you had before WildFPS changed anything?",
        button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function() FT.RestoreValues(FT.db.original, "your original settings") end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

SLASH_WFADAPTIVEGRAPHICS1 = "/adaptive"
SLASH_WFADAPTIVEGRAPHICS2 = "/adgfx"
SLASH_WFADAPTIVEGRAPHICS3 = "/wildfps"
SLASH_WFADAPTIVEGRAPHICS4 = "/wf"
SLASH_WFADAPTIVEGRAPHICS5 = "/wfps"
SlashCmdList["WFADAPTIVEGRAPHICS"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    if cmd == "" or cmd == "show" then UI.Toggle()
    elseif cmd == "wizard" then UI.ShowWizard()
    elseif cmd == "apply" then
        local id = arg ~= "" and arg or FT.DetectSituation()
        if FT.SIT_BY_ID[id] then FT.ApplySituation(id, "manual") else FT.Print("Situations: world, city, dungeon, raid, pvp, screenshot") end
    elseif cmd == "auto" then
        FT.db.autoSwitch = (arg == "on") or (arg == "" and not FT.db.autoSwitch)
        FT.Print("Auto-switching " .. (FT.db.autoSwitch and "on." or "off."))
    elseif cmd == "live" then
        if arg == "reset" then FT.AdaptResetLearning()
        else
            local on = (arg == "on") or (arg == "" and not FT.db.adaptive)
            if FT.SetAdaptive then FT.SetAdaptive(on) end
        end
    elseif cmd == "notices" then
        if arg == "off" or arg == "summary" or arg == "verbose" then FT.db.chatLevel = arg end
        FT.Log("Chat notices: " .. (FT.db.chatLevel or "summary") .. " (off | summary | verbose).", "user")
    elseif cmd == "logtab" then
        if arg == "off" then FT.SetLogTabDisabledForChar(true); FT.logFrame = nil; FT.logTabState = "disabled"; FT.Log("Chat log tab off for this character (panel log only).", "user")
        else FT.RecreateLogTab() end
    elseif cmd == "bench" then FT.StartBenchmark(tonumber(arg) or 30)
    elseif cmd == "restore" then StaticPopup_Show("WFADAPTIVEGRAPHICS_RESTORE")
    elseif cmd == "minimap" then
        FT.db.minimap.hide = not FT.db.minimap.hide
        if UI.mini then if FT.db.minimap.hide then UI.mini:Hide() else UI.mini:Show() end end
    elseif cmd == "fps" then
        FT.db.fpsMinimap = FT.db.fpsMinimap or {}
        FT.db.fpsMinimap.hide = not FT.db.fpsMinimap.hide
        UI.UpdateMinimapFps()
        FT.Print("FPS display on the minimap " .. (FT.db.fpsMinimap.hide and "off." or "on. Drag it to move it."))
    elseif cmd == "report" or cmd == "stutter" then
        if ns.Overlay and ns.Overlay.ShowExport then ns.Overlay:ShowExport() end
    else
        FT.Print("/wildfps  |  /wildfps wizard  |  /wildfps apply [world|city|dungeon|raid|pvp|screenshot]  |  /wildfps auto [on|off]  |  /wildfps live [on|off|reset] (Adaptive mode)  |  /wildfps notices [off|summary|verbose]  |  /wildfps logtab [on|off]  |  /wildfps bench [seconds]  |  /wildfps restore  |  /wildfps minimap  |  /wildfps fps  |  /wildfps report  |  /sa for stutter commands")
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        FT.InitDB()
    elseif event == "PLAYER_LOGIN" then
        if not FT.db then FT.InitDB() end
        FT.CaptureOriginal()   -- read-only: records current values
        FT.Regenerate()
        UI.BuildMinimapButton()
        UI.UpdateMinimapFps()
        FT.After(5, function() FT.LogTabSessionCheck() end)
        FT.After(8, function()
            local drift, buildChanged = FT.CheckDrift()
            if drift and (#drift > 0 or buildChanged) then
                FT.Log(ORANGE .. "Drift: " .. #drift .. " setting(s) differ from the last applied profile" .. (buildChanged and " and the game build changed" or "") .. "." .. R .. " Nothing was changed. Open /adaptive > Compare to review or re-apply.", "summary")
            end
            if not FT.db.wizardDone then
                FT.Log("Welcome! Your original settings were saved, your PC was scanned and profiles were built. The setup window shows what was done; everything can be changed or turned off there or with /adaptive.", "summary")
                UI.ShowWizard()
            end
        end)
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        if FT.db then FT.ScheduleCheck(2) end
        if FT.db and not FT.logTabChecked and not FT.logTabScheduled then
            FT.logTabScheduled = true
            FT.After(6, function() FT.logTabScheduled = false; FT.LogTabSessionCheck() end)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if FT.logTabRetry and FT.db then FT.logTabRetry = false; FT.LogTabSessionCheck() end
        if FT.pending then
            local p = FT.pending
            FT.pending = nil
            if FT.adapt then FT.adapt.pendingDir = nil end   -- the full profile supersedes any queued fine-tune
            FT.ApplySituation(p.id, p.reason)
        elseif FT.AdaptiveOnCombatEnd then
            FT.AdaptiveOnCombatEnd()
        end
    end
end)
