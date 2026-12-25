-- WildFPS "Performance" page: the built-in stutter monitor. Live status, top sources, recent hitches,
-- Lua errors and advice, with copy, reset-icon and clear-history buttons. Lives in the same window as
-- the graphics options; there is no second addon or window.
local _, ns = ...
local UI = ns.UI
local L = UI.L
local M = ns.L
local N = UI.N
local format = string.format
local floor = math.floor

local T = {
    SECTION = "Performance monitor",
    INTRO = "WildFPS watches frame times and addon cost while you play. It records hitches, names the addon likely behind them, watches Lua errors and gives advice. You can also open this page with /wildfps monitor.",
    MONITOR = "Monitor for stutters",
    MONITOR_TIP = "Records hitches and addon cost. Off: no frames or events are recorded.",
    ICON = "Show alert icon",
    ICON_TIP = "A movable WildFPS icon on screen. Hover it for live information. Click it to open this page. Drag it to move it.",
    ALERTS = "Show stutter alert pop-ups",
    ALERTS_TIP = "Small notices near the alert icon when a hitch or a Lua error is found.",
    NOW = "Right now",
    SOURCES = "Top stutter sources (since last cleared)",
    RECENT = "Recent hitches (newest first)",
    ERRORS = "Lua errors and blocked actions",
    ADVICE = "Advice",
    COPY = "Copy report",
    RESET = "Reset icon positions",
    CLEAR = "Clear history",
    COPY_TITLE = "Report text - press Ctrl+C to copy, Esc to close",
    CLEAR_CONFIRM = "Clear the stutter history?",
    CLEAR_CONFIRM_SUB = "This deletes every hitch, error and session WildFPS has saved. Counting starts fresh.",
    CLEAR_CONFIRM_BUTTON = "Clear history",
}

local CONTROL_X = 340
local LINE_H = 14

local window, page
local copyFrame, copyEdit
local refresh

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

local function showCopy(text)
    if not copyFrame then
        copyFrame = CreateFrame("Frame", "WildFPSCopyFrame", UIParent)
        copyFrame:SetSize(640, 440)
        copyFrame:SetPoint("CENTER")
        copyFrame:SetFrameStrata("DIALOG")
        copyFrame:EnableMouse(true)
        copyFrame:SetMovable(true)
        copyFrame:RegisterForDrag("LeftButton")
        copyFrame:SetScript("OnDragStart", copyFrame.StartMoving)
        copyFrame:SetScript("OnDragStop", copyFrame.StopMovingOrSizing)
        local bg = copyFrame:CreateTexture(nil, "BACKGROUND")
        bg:SetColorTexture(0, 0, 0, 0.94)
        bg:SetAllPoints()
        local title = copyFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText(T.COPY_TITLE)
        local close = UI.SmallButton(copyFrame, L.CLOSE)
        close:SetPoint("TOPRIGHT", -12, -8)
        close.action = function() copyFrame:Hide() end
        copyEdit = CreateFrame("EditBox", nil, copyFrame)
        copyEdit:SetMultiLine(true)
        copyEdit:SetAutoFocus(false)
        copyEdit:SetFontObject("ChatFontNormal")
        copyEdit:SetTextInsets(8, 8, 8, 8)
        copyEdit:SetPoint("TOPLEFT", 12, -40)
        copyEdit:SetPoint("BOTTOMRIGHT", -12, 12)
        copyEdit:SetScript("OnEscapePressed", function() copyFrame:Hide() end)
    end
    copyEdit:SetText(text or "")
    copyFrame:Show()
    copyEdit:SetFocus()
    copyEdit:HighlightText()
end

-- The text blocks the page shows; each returns a whole string (no more lines than the height allows).
local function statusText()
    local lines = {}
    if not ns.Monitor:IsMonitoring() then
        lines[#lines + 1] = "Stutter monitoring is off. No frames or events are recorded."
    else
        local state = "Calm"
        if ns.Detector and ns.Detector.GetSeverityLabel then state = ns.Detector:GetSeverityLabel() end
        lines[#lines + 1] = "Monitoring is on. State: " .. state .. "."
    end
    local fps = floor((tonumber(ns.plain(GetFramerate())) or 0) + 0.5)
    local lat = UI.Latency and UI.Latency() or 0
    lines[#lines + 1] = format("Now: %d fps, %d ms world latency.", fps, lat)
    if ns.Detector then
        local base, ready = ns.Detector:GetStatus()
        if base and base > 0 then
            lines[#lines + 1] = format("Normal frame time: %.1f ms%s.", base, ready and "" or " (still learning)")
        end
        local throttled, cvar = ns.Detector:IsThrottled()
        if throttled then
            local cap = ns.CapCVarLabel(cvar)
            lines[#lines + 1] = cap and format(M.TT_THROTTLED_CVAR, cap) or M.TT_THROTTLED_WHY
            lines[#lines + 1] = "Detection resumes on its own."
        end
    end
    local data = ns.DB.data
    if data and data.totals then
        local t = data.totals
        local dur = ns.FormatDuration(t.monitoredSec or 0)
        lines[#lines + 1] = format("Since last cleared: %d hitches (addons %d, game %d)%s.",
            t.all or 0, t.addon or 0, t.game or 0, dur and (", monitored " .. dur) or "")
    end
    return table.concat(lines, "\n")
end

local function sourcesText()
    local data = ns.DB.data
    if not data then return "No data yet." end
    local top = ns.DB:GetTopSources(5)
    if #top == 0 then return "No stutters recorded yet." end
    local lines = {}
    for i = 1, #top do
        local e = top[i]
        lines[#lines + 1] = format("%d. %s - %d hitches, worst %d ms", i, ns.AddonTitle(e.name), e.hitches or 0, ms(e.peakMs))
    end
    return table.concat(lines, "\n")
end

local function recentText()
    if not ns.DB.data then return "No data yet." end
    local recent = ns.DB:GetRecentHitches(7)
    if #recent == 0 then return "No hitches recorded yet." end
    local lines = {}
    for i = 1, #recent do
        local r = recent[i]
        lines[#lines + 1] = format("%s - %d ms - %s", ago(r.t), ms(r.ms), causeName(r))
    end
    return table.concat(lines, "\n")
end

local function errorsText()
    local lines = {}
    local rows, total = ns.Errors:Collect()
    if total == 0 then
        lines[#lines + 1] = "No Lua errors seen."
    else
        for i = 1, math.min(#rows, 5) do
            local r = rows[i]
            lines[#lines + 1] = format("%s - x%d", ns.Errors.RowTitle(r), r.n or 0)
        end
    end
    local blocked = ns.Errors:Blocked()
    if #blocked > 0 then
        lines[#lines + 1] = format("Blocked actions: %d", #blocked)
        for i = 1, math.min(#blocked, 2) do
            lines[#lines + 1] = format(" - %s x%d", ns.AddonTitle(blocked[i].name), blocked[i].n or 0)
        end
    end
    return table.concat(lines, "\n")
end

local function adviceText()
    if not ns.Advisor then return "" end
    local text = ns.Advisor:BuildAdviceText()
    if not text or text == "" then return "No advice yet. More hitch data is needed." end
    return text
end

local function updateTexts()
    if not page then return end
    page.status:SetText(statusText())
    page.sources:SetText(sourcesText())
    page.recent:SetText(recentText())
    page.errors:SetText(errorsText())
end

local OPTIONS = {
    { label = T.MONITOR, tip = T.MONITOR_TIP, row = true },
    { label = T.ICON, tip = T.ICON_TIP, row = true },
    { label = T.ALERTS, tip = T.ALERTS_TIP, row = true },
}

local function rowState(i)
    if i == 1 then return ns.Monitor:IsMonitoring() end
    if i == 2 then return ns.db.options.monitorIcon ~= false end
    return ns.db.options.monitorAlerts ~= false
end

local function setRow(i)
    if i == 1 then
        ns.Monitor:SetMonitoring(not ns.Monitor:IsMonitoring())
    elseif i == 2 then
        ns.db.options.monitorIcon = not (ns.db.options.monitorIcon ~= false)
        ns.Monitor:UpdateIcon()
    else
        ns.db.options.monitorAlerts = not (ns.db.options.monitorAlerts ~= false)
        if not ns.db.options.monitorAlerts then ns.Monitor:ClearToasts() end
    end
end

local function clearHistory()
    UI.Confirm(window, T.CLEAR_CONFIRM, T.CLEAR_CONFIRM_SUB, T.CLEAR_CONFIRM_BUTTON, function()
        ns.Monitor:ClearHistory()
        if UI.Flash then UI.Flash("Stutter history cleared.") end
        refresh()
    end)
end

local function resetPositions()
    ns.Monitor:ResetPositions()
    if UI.Flash then UI.Flash("Icon positions reset.") end
    refresh()
end

local function copyReport()
    showCopy(ns.Report.Text())
end

local function build(content, win)
    window, page = win, content
    page.flow = UI.Flow(content)

    page.monitorSection = UI.Section(content, T.SECTION)
    page.intro = UI.Description(content, "GameFontHighlight")
    page.intro:SetText(T.INTRO)
    page.intro:SetSpacing(2)
    page.rows = {}
    for i, option in ipairs(OPTIONS) do
        local row = UI.SettingRow(content, option.label, CONTROL_X)
        local function toggle() setRow(i); refresh() end
        UI.RowCheckbox(row, toggle)
        row.onClick = toggle
        page.rows[i] = row
    end

    page.buttons = UI.ButtonLine(content, { T.COPY, T.RESET, T.CLEAR })
    page.buttons.buttons[1].action = copyReport
    page.buttons.buttons[2].action = resetPositions
    page.buttons.buttons[3].action = clearHistory

    page.nowSection = UI.Section(content, T.NOW)
    page.status = UI.Description(content, "GameFontHighlight")
    page.status:SetSpacing(2)
    page.sourcesSection = UI.Section(content, T.SOURCES)
    page.sources = UI.Description(content, "GameFontHighlight")
    page.sources:SetSpacing(2)
    page.recentSection = UI.Section(content, T.RECENT)
    page.recent = UI.Description(content, "GameFontHighlight")
    page.recent:SetSpacing(2)
    page.errorsSection = UI.Section(content, T.ERRORS)
    page.errors = UI.Description(content, "GameFontHighlight")
    page.errors:SetSpacing(2)
    page.adviceSection = UI.Section(content, T.ADVICE)
    page.advice = UI.Description(content, "GameFontHighlight")
    page.advice:SetSpacing(2)
end

local function refreshPage(content)
    local flow, nodes = content.flow, {}
    updateTexts()
    content.advice:SetText(adviceText())

    flow:Start()
    flow:Add(content.monitorSection, N.SECTION_H, 0)
    flow:Add(content.intro, content.intro:GetStringHeight(), N.ROW_GAP, N.LABEL_X)
    for i, option in ipairs(OPTIONS) do
        local row = content.rows[i]
        row.control:Set(rowState(i))
        flow:Add(row, N.ROW_H)
        nodes[#nodes + 1] = UI.Node(window, row, function() setRow(i); refresh() end, {
            cursorX = N.LABEL_X - 6, onFocus = UI.RowFocus(row), tipRegion = row.tipAnchor,
            tip = { title = option.label, lines = { option.tip }, side = "above" },
        })
    end
    flow:Add(content.buttons, N.BUTTON_H)
    nodes[#nodes + 1] = UI.Node(window, content.buttons.buttons[1], copyReport, { tip = { title = T.COPY, lines = { "Shows the performance report as plain text, ready to copy and share." }, side = "right" } })
    nodes[#nodes + 1] = UI.Node(window, content.buttons.buttons[2], resetPositions, { tip = { title = T.RESET, lines = { "Puts the alert icon and the minimap FPS readout back in their default places." }, side = "right" } })
    nodes[#nodes + 1] = UI.Node(window, content.buttons.buttons[3], clearHistory, { tip = { title = T.CLEAR, lines = { T.CLEAR_CONFIRM_SUB }, side = "right" } })

    flow:Add(content.nowSection, N.SECTION_H, 0)
    flow:Add(content.status, LINE_H * 6, N.ROW_GAP, N.LABEL_X)
    flow:Add(content.sourcesSection, N.SECTION_H, 0)
    flow:Add(content.sources, LINE_H * 6, N.ROW_GAP, N.LABEL_X)
    flow:Add(content.recentSection, N.SECTION_H, 0)
    flow:Add(content.recent, LINE_H * 8, N.ROW_GAP, N.LABEL_X)
    flow:Add(content.errorsSection, N.SECTION_H, 0)
    flow:Add(content.errors, LINE_H * 8, N.ROW_GAP, N.LABEL_X)
    flow:Add(content.adviceSection, N.SECTION_H, 0)
    flow:Add(content.advice, math.max(20, content.advice:GetStringHeight()), N.ROW_GAP, N.LABEL_X)
    flow:Finish()
    return nodes
end

local function tickPage(content)
    if not content or not content.status then return end
    local sig = statusText() .. sourcesText() .. recentText() .. errorsText()
    if sig == content.lastSig then return end
    content.lastSig = sig
    updateTexts()
end

local function refreshPageNow()
    if window then window:Refresh() end
end
refresh = refreshPageNow

UI.AddPage({ key = "monitor", order = 4, title = function() return L.TAB_MONITOR end, build = build, refresh = refreshPage, tick = tickPage })
