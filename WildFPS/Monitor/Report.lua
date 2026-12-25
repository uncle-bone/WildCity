-- WildFPS performance monitor: plain-text report for copying or sharing.
local _, ns = ...
local L = ns.L
local DB = ns.DB
local format = string.format
local floor = math.floor

local Report = {}
ns.Report = Report

local function ms(v) return floor((tonumber(v) or 0) + 0.5) end

local function ago(timestamp)
    local diff = time() - (tonumber(timestamp) or time())
    if diff < 0 then diff = 0 end
    if diff < 60 then return format(L.TT_TIME_SEC, diff) end
    if diff < 3600 then return format(L.TT_TIME_MIN, floor(diff / 60)) end
    return format(L.TT_TIME_HOUR, floor(diff / 3600))
end

local function causeName(r)
    if r.isAddon then
        if r.culprit then return ns.CulpritLabel(r) end
        return L.UNKNOWN_SOURCE
    end
    return ns.StripColor(L[r.causeKey or "HEADLINE_ENGINE"] or "Engine")
end

function Report.Text()
    local data = DB.data
    if not data then return "No performance data yet." end
    DB:FoldSharedHosts()

    local out, add = {}, nil
    add = function(s) out[#out + 1] = s end
    local version
    local getMeta = C_AddOns and C_AddOns.GetAddOnMetadata
    if type(getMeta) == "function" then
        local ok, value = pcall(getMeta, ns.ADDON, "Version")
        if ok and type(value) == "string" then version = value end
    end

    add("WildFPS performance report")
    add(format("Generated %s%s", date("%Y-%m-%d %H:%M"), version and (" - WildFPS " .. version) or ""))
    add("")

    local t = data.totals or {}
    local dur = ns.FormatDuration(t.monitoredSec or 0)
    add("Totals since last cleared")
    add(format("Hitches: %d (addons %d, game %d)%s", t.all or 0, t.addon or 0, t.game or 0, dur and (", monitored " .. dur) or ""))
    if (t.throttledSec or 0) > 0 then
        local paused = ns.FormatDuration(t.throttledSec or 0)
        if paused then add("Paused under a frame cap: " .. paused) end
    end
    local status, ready = ns.Detector and ns.Detector:GetStatus()
    if status and status > 0 then
        add(format("Normal frame time: %.1f ms%s", status, ready and "" or " (still learning)"))
    end
    local throttled, cvar = ns.Detector and ns.Detector:IsThrottled()
    if throttled then
        local cap = ns.CapCVarLabel(cvar)
        add(cap and format(L.TT_THROTTLED_CVAR, cap) or L.TT_THROTTLED_WHY)
    end

    add("")
    add("Top stutter sources (since last cleared)")
    local top = DB:GetTopSources(8)
    if #top == 0 then
        add("None recorded yet.")
    else
        for i = 1, #top do
            local e = top[i]
            add(format("%d. %s - %d hitches, worst %d ms", i, ns.AddonTitle(e.name), e.hitches or 0, ms(e.peakMs)))
        end
    end

    add("")
    add("Recent hitches (newest first)")
    local recent = DB:GetRecentHitches(12)
    if #recent == 0 then
        add("None recorded yet.")
    else
        for i = 1, #recent do
            local r = recent[i]
            add(format("%s - %d ms - %s", ago(r.t), ms(r.ms), causeName(r)))
        end
    end

    add("")
    add("Lua errors")
    local errRows, errTotal = ns.Errors:Collect()
    if errTotal == 0 then
        add("None seen.")
    else
        for i = 1, math.min(#errRows, 8) do
            local r = errRows[i]
            add(format("%s - x%d", ns.Errors.RowTitle(r), r.n or 0))
        end
    end
    local blocked = ns.Errors:Blocked()
    if #blocked > 0 then
        add("")
        add("Blocked actions")
        for i = 1, math.min(#blocked, 8) do
            add(format("%s - x%d", ns.AddonTitle(blocked[i].name), blocked[i].n or 0))
        end
    end

    if ns.Tracking then
        add("")
        add("Sessions")
        local live, running = ns.Tracking:GetLiveSummary()
        local liveDur = live and ns.FormatDuration((live.minutes or 0) * 60)
        if live and liveDur then
            add(format("This session (%s): %s, avg %.1f ms, p95 %.1f ms, worst %.1f ms, %d hitches",
                running and "running" or "last", liveDur, live.avgMs or 0, live.p95 or 0, live.worstMs or 0, live.hitchCount or 0))
        else
            add("No session data yet.")
        end
        local sessions = data.sessions or {}
        for i = math.max(1, #sessions - 4), #sessions do
            local s = sessions[i]
            local sdur = ns.FormatDuration((s.minutes or 0) * 60)
            if sdur then
                add(format("%s - %s, avg %.1f ms, p95 %.1f ms, %d hitches%s",
                    tostring(s.zoneName or "?"), sdur, s.avgMs or 0, s.p95 or 0, s.hitchCount or 0,
                    s.endReason and (" (" .. tostring(s.endReason) .. ")") or ""))
            end
        end
        local incidents = ns.Tracking:GetIncidents()
        if #incidents > 0 then
            add("")
            add("Incidents (hitches close together)")
            for i = math.max(1, #incidents - 4), #incidents do
                local inc = incidents[i]
                add(format("%d hitches, worst %d ms, %s", inc.count or 0, ms(inc.worst and inc.worst.ms), ago(inc.firstT)))
            end
        end
    end

    if ns.Advisor then
        add("")
        add("Advice")
        add(ns.Advisor:BuildAdviceText())
    end
    return table.concat(out, "\n")
end
