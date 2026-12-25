-- WildFPS performance monitor: runs the stutter engine inside WildFPS and owns the on-screen alert icon,
-- its pop-up alerts and the live tooltip. One addon, one saved settings table, one window.
local addonName, ns = ...
local UI = ns.UI
local L = UI.L
local M = ns.L
local DB = ns.DB
local Detector = ns.Detector
local Errors = ns.Errors
local Tracking = ns.Tracking
local Listeners = ns.Listeners
local STATE, COLOR = ns.STATE, ns.COLOR
local format, floor = string.format, math.floor

local Monitor = { currentState = STATE.CALM }
ns.Monitor = Monitor

local LOGO = "Interface\\AddOns\\WildFPS\\Media\\logo"
local MINIMAP_BG = "Interface\\Minimap\\UI-Minimap-Background"
local HOVER = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"
local TICK_EVERY, ERROR_CHECK_SEC, TOAST_HOLD, TOAST_MAX = 0.25, 1, 4, 4

local icon, ticker, combatStart, errCheckIn, freshErrors, hasErrors
local toasts, toastFrames = {}, {}

local function ms(v) return floor((tonumber(v) or 0) + 0.5) end

local function ago(timestamp)
    local diff = time() - (tonumber(timestamp) or time())
    if diff < 0 then diff = 0 end
    if diff < 60 then return format(M.TT_TIME_SEC, diff) end
    if diff < 3600 then return format(M.TT_TIME_MIN, floor(diff / 60)) end
    return format(M.TT_TIME_HOUR, floor(diff / 3600))
end

local function causeName(r)
    if r.isAddon then
        if r.culprit then return ns.CulpritLabel(r) end
        return M.UNKNOWN_SOURCE
    end
    return ns.StripColor(L[r.causeKey or "HEADLINE_ENGINE"] or "Engine")
end

function Monitor:IsMonitoring()
    return not (DB.settings and DB.settings.monitoring == false)
end

function Monitor:SetMonitoring(on)
    local s = DB.settings
    if not s then return end
    if on then
        if s.monitoring ~= false then return ns.log("Stutter monitoring is on.") end
        s.monitoring = true
        Detector:RebuildAddonList()
        if Tracking then Tracking:StartSession("monitoring on") end
        Detector:Enable()
        ns.log("Stutter monitoring is on.")
    else
        if s.monitoring == false then return ns.log("Stutter monitoring is off.") end
        s.monitoring = false
        if Tracking then Tracking:FinishSession("monitoring off") end
        Detector:Disable()
        self:ClearToasts()
        ns.log("Stutter monitoring is off. No frames or events are recorded.")
    end
    self:UpdateIcon()
end

function Monitor:ClearToasts()
    for i = 1, #toastFrames do toastFrames[i]:Hide() end
    wipe(toasts)
end

function Monitor:ErrorsFlashing()
    return Errors:Fresh() > 0
end

-- One toast frame per slot, reused as they stack.
local function toastFrame(i)
    local f = toastFrames[i]
    if f then return f end
    f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(180, 22)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(21)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetColorTexture(0.05, 0.05, 0.05, 0.9)
    f.bg:SetAllPoints()
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.label:SetPoint("LEFT", 8, 0)
    f.label:SetPoint("RIGHT", -8, 0)
    f.label:SetJustifyH("LEFT")
    f.label:SetWordWrap(false)
    f:Hide()
    toastFrames[i] = f
    return f
end

local function pushToast(t)
    t.expiresAt = GetTime() + (t.hold or TOAST_HOLD)
    table.insert(toasts, 1, t)
    while #toasts > TOAST_MAX do table.remove(toasts) end
    Monitor:UpdateToasts()
end

-- Live hitch alert (called by the Detector on every committed hitch). Repeats from one source merge into one alert.
function Monitor:PushToast(key, name, isAddon, msValue)
    if not self:IsMonitoring() then return end
    if not (ns.db and ns.db.options.monitorAlerts) then return end
    msValue = tonumber(msValue) or 0
    for i = 1, #toasts do
        local t = toasts[i]
        if t.key == key then
            t.count = t.count + 1
            if msValue > t.peakMs then t.peakMs = msValue end
            t.expiresAt = GetTime() + TOAST_HOLD
            self:UpdateToasts()
            return
        end
    end
    pushToast({ key = key, name = name or M.UNKNOWN_SOURCE, count = 1, peakMs = msValue })
end

function Monitor:PushSummaryToast(text, color, hold)
    if not (ns.db and ns.db.options.monitorAlerts) then return end
    pushToast({ key = "summary", summary = true, text = text, color = color or COLOR[STATE.ELEVATED], hold = hold or 8 })
end

function Monitor:PushErrorToast()
    local _, top = Errors:Fresh()
    if top and top.name == Errors.GAME then
        self:PushSummaryToast(M.TOAST_LUA_ERROR_GAME, COLOR[STATE.CRITICAL], 12)
    elseif top and top.name ~= Errors.UNKNOWN then
        self:PushSummaryToast(format(M.TOAST_LUA_ERROR, ns.AddonTitle(top.name)), COLOR[STATE.CRITICAL], 12)
    else
        self:PushSummaryToast(M.TOAST_LUA_ERROR_UNKNOWN, COLOR[STATE.CRITICAL], 12)
    end
end

local function toastColor(t)
    if t.summary then return t.color or COLOR[STATE.ELEVATED] end
    local s = DB.settings
    if t.peakMs >= (s.criticalFrameMs or 100) then return COLOR[STATE.CRITICAL] end
    if t.peakMs >= (s.hitchThresholdMs or 50) then return COLOR[STATE.ELEVATED] end
    return COLOR[STATE.CALM]
end

function Monitor:UpdateToasts()
    local now = GetTime()
    for i = #toasts, 1, -1 do
        if (toasts[i].expiresAt or 0) <= now then table.remove(toasts, i) end
    end

    local visible = icon and icon:IsShown()
    local below = true
    if visible then
        local height = UIParent:GetHeight() or 0
        below = (icon:GetTop() or 0) > height * 0.45
    end
    for i = 1, #toastFrames do
        local f = toastFrames[i]
        local t = toasts[i]
        if not t then
            f:Hide()
        else
            local r, g, b = unpack(toastColor(t))
            local text
            if t.summary then
                text = t.text or ""
            elseif t.count > 1 then
                text = format(M.TOAST_MANY, t.name, t.count, ms(t.peakMs))
            else
                text = format(M.TOAST_ONE, t.name, ms(t.peakMs))
            end
            f.label:SetText(text)
            f.label:SetTextColor(r, g, b)
            f:SetWidth(math.max(60, floor((f.label:GetStringWidth() or 0) + 20)))
            f:ClearAllPoints()
            local offset = 4 + (i - 1) * 26
            if visible then
                if below then f:SetPoint("TOP", icon, "BOTTOM", 0, -offset)
                else f:SetPoint("BOTTOM", icon, "TOP", 0, offset) end
            else
                f:SetPoint("TOP", UIParent, "TOP", 0, -140 - (i - 1) * 26)
            end
            f:Show()
        end
    end
end

local function iconTip()
    local lines = {}
    local function add(text, color) lines[#lines + 1] = color and { text = text, color = color } or text end

    if not Monitor:IsMonitoring() then
        add("Stutter monitoring is off.", { 0.8, 0.8, 0.8 })
    else
        local c = COLOR[Monitor.currentState or STATE.CALM] or COLOR[STATE.CALM]
        add(format(M.TT_SEVERITY, Detector:GetSeverityLabel()), c)
    end
    local throttled, cvar = Detector:IsThrottled()
    if throttled then
        add(M.TT_THROTTLED, COLOR.THROTTLED)
        local cap = ns.CapCVarLabel(cvar)
        add(cap and format(M.TT_THROTTLED_CVAR, cap) or M.TT_THROTTLED_WHY, { 0.65, 0.65, 0.65 })
    end

    local fps = floor((tonumber(ns.plain(GetFramerate())) or 0) + 0.5)
    local lat = UI.Latency and UI.Latency() or 0
    local green, red = COLOR[STATE.CALM], COLOR[STATE.CRITICAL]
    local fpsOk = not UI.FpsHealthy or UI.FpsHealthy(fps)
    local msOk = not UI.LatencyHealthy or UI.LatencyHealthy(lat)
    add(format("Now: %d fps.", fps), fpsOk and green or red)
    add(format("Latency: %d ms.", lat), msOk and green or red)

    local errCount = Errors:Fresh()
    if errCount > 0 then
        add(format("%d Lua error%s seen.", errCount, errCount == 1 and "" or "s"), { 1, 0.35, 0.35 })
        local rows = Errors:Collect()
        for i = 1, math.min(#rows, 3) do
            add(format(" - %s x%d", Errors.RowTitle(rows[i]), rows[i].n or 0), { 1, 0.35, 0.35 })
        end
    end

    local recent = DB:GetRecentHitches(4)
    if #recent > 0 then
        add(M.TT_RECENT_HEADER, { 1, 0.82, 0.2 })
        for i = 1, #recent do
            local r = recent[i]
            add(format("%s - %d ms - %s", ago(r.t), ms(r.ms), causeName(r)), { 0.9, 0.9, 0.9 })
        end
    end
    local top = DB:GetTopSources(3)
    if #top > 0 then
        add(M.TT_TOP_HEADER, { 1, 0.82, 0.2 })
        for i = 1, #top do
            local e = top[i]
            add(format("%s - %d hitches, worst %d ms", ns.AddonTitle(e.name), e.hitches or 0, ms(e.peakMs)), { 0.9, 0.9, 0.9 })
        end
    end
    add("Left-click: open Performance. Drag: move.", { 0.6, 0.6, 0.6 })
    return { title = L.TITLE, lines = lines, side = "left" }
end

function Monitor:PlaceIcon()
    if not icon then return end
    local pos = ns.db and ns.db.options.monitorIconPos
    icon:ClearAllPoints()
    if type(pos) == "table" and tonumber(pos.x) and tonumber(pos.y) then
        icon:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    else
        icon:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -18, -150)
    end
end

local function dragIcon(self)
    self:SetMovable(true)
    self.dragging = true
    self:StartMoving()
end

local function stopIconDrag(self)
    self:StopMovingOrSizing()
    self.dragging = nil
    self.dragEnded = GetTime()
    local left, top = self:GetLeft(), self:GetTop()
    if left and top and ns.db then
        local width, height = UIParent:GetWidth(), UIParent:GetHeight()
        local x = math.max(0, math.min(left, math.max(0, width - self:GetWidth())))
        local y = math.max(math.min(height, self:GetHeight()), math.min(top, height))
        ns.db.options.monitorIconPos = { x = x, y = y }
        Monitor:PlaceIcon()
    end
end

local function buildIcon()
    local button = CreateFrame("Button", "WildFPSAlertIcon", UIParent)
    button:SetSize(38, 38)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(20)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button.bg = button:CreateTexture(nil, "BACKGROUND")
    button.bg:SetTexture(MINIMAP_BG)
    button.bg:SetSize(38, 38)
    button.bg:SetPoint("CENTER")
    button.logo = button:CreateTexture(nil, "ARTWORK")
    button.logo:SetTexture(LOGO)
    button.logo:SetDesaturated(true)
    button.logo:SetSize(24, 24)
    button.logo:SetPoint("CENTER")
    local hov = button:CreateTexture(nil, "HIGHLIGHT")
    hov:SetTexture(HOVER)
    hov:SetSize(46, 46)
    hov:SetPoint("CENTER")
    button.badge = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    button.badge:SetPoint("TOPRIGHT", 4, 2)
    button.badge:SetText("!")
    button.badge:Hide()
    button:SetScript("OnDragStart", dragIcon)
    button:SetScript("OnDragStop", stopIconDrag)
    button:SetScript("OnClick", function(self)
        if self.dragging or (self.dragEnded and GetTime() - self.dragEnded < 0.2) then return end
        UI.OpenPanel("monitor")
    end)
    button:SetScript("OnEnter", function(self)
        self.bg:SetVertexColor(1, 1, 1, 1)
        UI.Tooltip(self, iconTip())
    end)
    button:SetScript("OnLeave", function(self)
        self.bg:SetVertexColor(0.8, 0.8, 0.8, 1)
        UI.HideTooltip(self)
    end)
    icon = button
    Monitor:PlaceIcon()
end

function Monitor:UpdateIcon()
    if not (ns.db and DB.settings) then return end
    if not icon then buildIcon() end
    if ns.db.options.monitorIcon == false then
        UI.HideTooltip(icon)
        icon:Hide()
        return
    end
    self:PlaceIcon()
    icon:Show()

    local fresh = Errors:Fresh() > 0
    local fps = floor((tonumber(ns.plain(GetFramerate())) or 0) + 0.5)
    local lat = UI.Latency and UI.Latency() or 0
    local fpsOk = not UI.FpsHealthy or UI.FpsHealthy(fps)
    local msOk = not UI.LatencyHealthy or UI.LatencyHealthy(lat)
    local state = self.currentState or STATE.CALM
    -- Green when all is well, amber when the monitor sees a hitch, red for a real issue. Off or capped: grey.
    local color, alert
    if not self:IsMonitoring() or self.throttled then
        color, alert = COLOR.THROTTLED, false
    elseif fresh or state == STATE.CRITICAL or not fpsOk or not msOk then
        color, alert = COLOR[STATE.CRITICAL], true
    elseif state == STATE.ELEVATED then
        color, alert = COLOR[STATE.ELEVATED], true
    else
        color, alert = COLOR[STATE.CALM], false
    end
    icon.logo:SetVertexColor(color[1], color[2], color[3])
    icon.bg:SetVertexColor(0.8, 0.8, 0.8, 1)
    icon.badge:SetTextColor(color[1], color[2], color[3])
    icon.badge:SetShown(alert)
    if UI.TooltipOwner and UI.TooltipOwner() == icon then UI.Tooltip(icon, iconTip()) end
end

function Monitor:Refresh(state)
    self.currentState = state or STATE.CALM
    self:UpdateIcon()
end

function Monitor:SetThrottled(on, cvar)
    on = on and true or false
    if self.throttled == on and self.throttleCVar == cvar then return end
    self.throttled, self.throttleCVar = on, cvar
    if on then self:ClearToasts() end
    self:UpdateIcon()
end

-- Post-combat pull summary, kept in the last-5-pulls list and shown as one alert.
function Monitor:ShowPullSummary(sinceTime)
    local sum = DB:EndPull()
    if not sum then return end
    local duration = time() - (sinceTime or time())
    if duration < 5 and sum.total == 0 then return end
    local gameCount = sum.total - sum.addonCount
    DB:RecordPull({
        endedAt = time(), total = sum.total, addonCount = sum.addonCount, gameCount = gameCount,
        worstAnyMs = sum.worstAnyMs, worstTitle = sum.worstTitle, worstMs = sum.worstMs,
    })
    local text
    if sum.total == 0 then
        text = M.SUMMARY_PULL_CLEAN
    elseif sum.worstTitle then
        text = format(M.SUMMARY_PULL_WORST, sum.total, ns.AddonTitle(sum.worstCulprit, sum.worstTitle), ms(sum.worstMs), gameCount)
    else
        text = format(M.SUMMARY_PULL, sum.total, sum.addonCount, gameCount)
    end
    local color
    if sum.total == 0 then
        color = COLOR[STATE.CALM]
    elseif (sum.worstAnyMs or 0) >= (DB.settings.criticalFrameMs or 100) then
        color = COLOR[STATE.CRITICAL]
    else
        color = COLOR[STATE.ELEVATED]
    end
    self:PushSummaryToast(text, color, 8)
end

function Monitor:ClearHistory()
    DB:ClearHistory()
    self:ClearToasts()
end

function Monitor:ResetPositions()
    if not ns.db then return end
    ns.db.options.monitorIconPos = nil
    ns.db.options.fpsPos = nil
    self:PlaceIcon()
    if UI.UpdateMinimapFps then UI.UpdateMinimapFps() end
end

function Monitor:Create()
    if not icon then buildIcon() end
    if not ticker and C_Timer and C_Timer.NewTicker then ticker = C_Timer.NewTicker(TICK_EVERY, function() Monitor:Tick() end) end
    self:UpdateIcon()
    self:UpdateToasts()
end

function Monitor:Tick()
    if not (ns.db and DB.data) then return end
    errCheckIn = (errCheckIn or 0) - TICK_EVERY
    if errCheckIn <= 0 then
        errCheckIn = ERROR_CHECK_SEC
        local fresh = Errors:Fresh() > 0
        local newRun = fresh and not freshErrors
        freshErrors = fresh
        hasErrors = fresh
        if newRun and self:IsMonitoring() then self:PushErrorToast() end
    end
    self:UpdateIcon()
    self:UpdateToasts()
end

ns.On("FSG_READY", function()
    if not DB.data then DB:Init() end
    if ns.Settings and ns.Settings.Invalidate then ns.Settings:Invalidate() end
    Monitor:UpdateIcon()
end)

ns.On("ADDON_LOADED", function(name)
    if name ~= addonName and DB.data then Detector:RebuildAddonList() end
end)

ns.On("PLAYER_LOGIN", function()
    if not DB.data then DB:Init() end
    Monitor:Create()
    Detector:RebuildAddonList()
    if Listeners and Listeners.Install then Listeners:Install() end
    if DB.settings.monitoring == false then
        Detector:Disable()
    else
        if Tracking then Tracking:StartSession("login") end
        Detector:Enable()
    end
    Monitor:UpdateIcon()
end)

ns.On("PLAYER_ENTERING_WORLD", function()
    if not DB.data then return end
    Detector:StartGrace()
    Detector:RebuildAddonList()
    if Tracking then Tracking:NoteZone() end
    if DB.settings.monitoring ~= false then Detector:SampleAddonMemory() end
end)

ns.On("PLAYER_LOGOUT", function()
    if DB.data and Tracking then Tracking:FinishSession("logout") end
end)

for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do
    ns.On(event, function()
        if DB.data and Tracking then Tracking:NoteZone() end
    end)
end

ns.On("FSG_COMBAT_START", function()
    combatStart = time()
    if DB.data then DB:BeginPull() end
end)

ns.On("FSG_COMBAT_END", function()
    if DB.data then Monitor:ShowPullSummary(combatStart) end
end)

function ns.commands.monitor(args)
    local word = args and args[1]
    if word == "on" or word == "off" then
        Monitor:SetMonitoring(word == "on")
    else
        UI.OpenPanel("monitor")
    end
end
