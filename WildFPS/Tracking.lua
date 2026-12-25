local _, ns = ...

-- ---------------------------------------------------------------------------
-- Extra tracking for WildFPS: play sessions with frame-time percentiles,
-- incidents (hitches grouped in time), post-hitch addon memory growth, GC
-- totals in hitch frames, and per-addon time summed over hitch frames.
-- ---------------------------------------------------------------------------

local DB = ns.DB

local floor, format, max, min = math.floor, string.format, math.max, math.min
local tinsert, tremove, tsort = table.insert, table.remove, table.sort
local pcall, type, pairs = pcall, type, pairs

local T = {}
ns.Tracking = T

local SESSION_CAP        = 20
local CLUSTER_GAP_SEC    = 5
local MEM_POST_SPIKE_SEC = 10   -- scan addon memory this long after a hitch
local MEM_MIN_GAP_SEC    = 30   -- ... but never more often than this
local MEM_LOAD_MIN_GAP   = 60   -- loading-screen scan keeps its old gap
local MEM_SUPPRESS_SEC   = 0.5  -- hide the scan's own cost from detection
local MAX_SHARE_ADDONS   = 8

local state = {
    session        = nil,
    zone           = nil,
    lastScanAt     = nil,
    nextMemScanAt  = nil,
    memScanFailed  = nil,
}

local function round(v, places)
    local m = 10 ^ (places or 0)
    return floor((v or 0) * m + 0.5) / m
end

-- C_AddOns.IsAddOnLoaded returns a single boolean on current clients; older
-- builds returned (name, loaded) or (name, title, loaded). Accept both shapes.
local function loadedAddon(C, i, name)
    if type(C) ~= "table" or type(C.IsAddOnLoaded) ~= "function" then return false end
    local ok, a, b, c = pcall(C.IsAddOnLoaded, i)
    if ok and (a == true or b == true or c == true) then return true end
    if name ~= nil then
        local ok2, a2, b2, c2 = pcall(C.IsAddOnLoaded, name)
        if ok2 and (a2 == true or b2 == true or c2 == true) then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Zone
-- ---------------------------------------------------------------------------
function T:RefreshZone()
    local mapID, name
    local C = rawget(_G, "C_Map")
    if type(C) == "table" and type(C.GetBestMapForUnit) == "function" then
        local ok, id = pcall(C.GetBestMapForUnit, "player")
        if ok and type(id) == "number" and id > 0 then
            mapID = id
            if type(C.GetMapInfo) == "function" then
                local ok2, info = pcall(C.GetMapInfo, id)
                if ok2 and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
                    name = info.name
                end
            end
        end
    end
    if not name and type(GetZoneText) == "function" then
        local ok, z = pcall(GetZoneText)
        if ok and type(z) == "string" and z ~= "" then name = z end
    end
    if not name then name = "unknown zone" end
    state.zone = {
        name  = name,
        mapID = mapID,
        key   = mapID and ("map:" .. mapID) or ("zone:" .. name),
    }
end

function T:NoteZone()
    self:RefreshZone()
    local sess = state.session
    local z = state.zone
    if not (sess and z) then return end
    if not sess.zoneKey then
        sess.zoneKey = z.key
        sess.zoneName = z.name
        sess.mapID = z.mapID
    end
    local zones = sess.zones
    for i = 1, #zones do
        if zones[i] == z.name then return end
    end
    zones[#zones + 1] = z.name
end

-- ---------------------------------------------------------------------------
-- Addon versions
-- ---------------------------------------------------------------------------
function T:CollectAddonVersions()
    local out = {}
    local C = rawget(_G, "C_AddOns")
    if type(C) ~= "table" or type(C.GetNumAddOns) ~= "function" then return out end
    local okN, n = pcall(C.GetNumAddOns)
    if not okN or type(n) ~= "number" then return out end
    local meta = C.GetAddOnMetadata
    for i = 1, n do
        local name
        if type(C.GetAddOnInfo) == "function" then
            local okI, a = pcall(C.GetAddOnInfo, i)
            if okI then name = a end
        end
        if type(name) == "string" and name ~= "" and name ~= ns.ADDON and not name:find("^Blizzard_") then
            if loadedAddon(C, i, name) then
                local ver
                if type(meta) == "function" then
                    local okM, v = pcall(meta, name, "Version")
                    if okM and type(v) == "string" and v ~= "" then
                        ver = ns.StripColor and ns.StripColor(v) or v
                    end
                end
                out[name] = ver or "?"
            end
        end
    end
    return out
end

function T:DiffVersions(old, new)
    local updated, added, removed = {}, {}, {}
    old, new = old or {}, new or {}
    for name, ver in pairs(new) do
        local before = old[name]
        if before == nil then
            added[#added + 1] = { name = name, to = ver }
        elseif before ~= ver then
            updated[#updated + 1] = { name = name, from = before, to = ver }
        end
    end
    for name, ver in pairs(old) do
        if new[name] == nil then
            removed[#removed + 1] = { name = name, from = ver }
        end
    end
    local function byName(a, b) return a.name < b.name end
    tsort(updated, byName)
    tsort(added, byName)
    tsort(removed, byName)
    return updated, added, removed
end

-- ---------------------------------------------------------------------------
-- Frame-time histogram (one session)
-- ---------------------------------------------------------------------------
-- Buckets: 0.5 ms under 50 ms, 1 ms under 100 ms, 5 ms under 1 s,
-- 50 ms under 5 s, then one 10 s overflow bucket.
-- ---------------------------------------------------------------------------
local function bucketOf(ms)
    if ms < 50 then return floor(ms * 2) / 2 end
    if ms < 100 then return floor(ms) end
    if ms < 1000 then return floor(ms / 5) * 5 end
    if ms < 5000 then return floor(ms / 50) * 50 end
    return 10000
end

-- Lower edge of the bucket that holds the q quantile (q in 0..1).
function T:Percentile(hist, total, q)
    if not hist or not total or total <= 0 then return 0 end
    local keys = {}
    for k in pairs(hist) do
        if type(k) == "number" then keys[#keys + 1] = k end
    end
    if #keys == 0 then return 0 end
    tsort(keys)
    local target = total * q
    local cum = 0
    for i = 1, #keys do
        cum = cum + (hist[keys[i]] or 0)
        if cum >= target then return keys[i] end
    end
    return keys[#keys] or 0
end

-- ---------------------------------------------------------------------------
-- Sessions
-- ---------------------------------------------------------------------------
function T:StartSession(reason)
    if state.session then self:FinishSession("replaced by a new session") end
    self:RefreshZone()
    local data = DB.data
    local id = (data.nextSessionId or 0) + 1
    data.nextSessionId = id
    local player = "?"
    if type(UnitName) == "function" then
        local ok, name = pcall(UnitName, "player")
        if ok and type(name) == "string" and name ~= "" then player = name end
    end
    local sess = {
        id            = id,
        startedAt     = time(),
        startClock    = GetTime(),
        reason        = reason or "login",
        player        = player,
        zones         = {},
        hist          = {},
        frames        = 0,
        sumMs         = 0,
        maxMs         = 0,
        hitchCount    = 0,
        worstMs       = 0,
        addonVersions = self:CollectAddonVersions(),
    }
    state.session = sess
    self:NoteZone()
end

function T:Summarize(sess)
    if not sess then return nil end
    local now = GetTime()
    local minutes
    if sess.minutes then
        minutes = sess.minutes
    else
        minutes = (now - (sess.startClock or now)) / 60
        if minutes <= 0 or minutes > 24 * 60 then
            minutes = (time() - (sess.startedAt or time())) / 60
        end
        if minutes < 0.01 then minutes = 0.01 end
    end
    local total = sess.frames or 0
    return {
        id            = sess.id,
        startedAt     = sess.startedAt,
        endedAt       = sess.endedAt,
        minutes       = round(minutes, 2),
        frames        = total,
        avgMs         = total > 0 and round((sess.sumMs or 0) / total, 1) or 0,
        maxMs         = round(sess.maxMs or 0, 1),
        p50           = round(self:Percentile(sess.hist or {}, total, 0.50), 1),
        p95           = round(self:Percentile(sess.hist or {}, total, 0.95), 1),
        p99           = round(self:Percentile(sess.hist or {}, total, 0.99), 1),
        hitchCount    = sess.hitchCount or 0,
        hitchPerMin   = round((sess.hitchCount or 0) / minutes, 2),
        worstMs       = round(sess.worstMs or 0, 1),
        zoneKey       = sess.zoneKey,
        zoneName      = sess.zoneName,
        mapID         = sess.mapID,
        zones         = sess.zones or {},
        addonVersions = sess.addonVersions,
        player        = sess.player,
        reason        = sess.reason,
        endReason     = sess.endReason,
    }
end

function T:FinishSession(reason)
    local sess = state.session
    if not sess then return nil end
    state.session = nil
    local sum = self:Summarize(sess)
    sum.endedAt = time()
    sum.endReason = reason or "logout"
    local current = self:CollectAddonVersions()
    local updated, added, removed = self:DiffVersions(sess.addonVersions, current)
    sum.updatedDuring = #updated > 0 and updated or nil
    sum.addedDuring = #added > 0 and added or nil
    sum.removedDuring = #removed > 0 and removed or nil
    local data = DB.data
    data.sessions = data.sessions or {}
    tinsert(data.sessions, sum)
    while #data.sessions > SESSION_CAP do tremove(data.sessions, 1) end
    state.nextMemScanAt = nil
    return sum
end

-- Live summary of the running session (or the last finished one).
function T:GetLiveSummary()
    if state.session then
        return self:Summarize(state.session), true
    end
    local sessions = DB.data and DB.data.sessions
    local last = sessions and sessions[#sessions]
    if last then return last, false end
    return nil, false
end

-- Last finished session in the same zone (map) as this summary.
function T:FindPreviousSession(sess)
    local sessions = DB.data and DB.data.sessions
    if not (sessions and sess and sess.zoneKey) then return nil end
    for i = #sessions, 1, -1 do
        local s = sessions[i]
        if s.id ~= sess.id and s.zoneKey and s.zoneKey == sess.zoneKey then
            return s
        end
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- Per-frame feed from the Detector (skips grace/throttled frames)
-- ---------------------------------------------------------------------------
function T:OnFrame(now, elapsed, frameMs, inGrace, gcThisFrame, allocKB)
    local sess = state.session
    if not sess then return end
    if not inGrace and type(frameMs) == "number" and frameMs > 0 then
        local ms = frameMs
        if ms > 10000 then ms = 10000 end
        local bucket = bucketOf(ms)
        local hist = sess.hist
        hist[bucket] = (hist[bucket] or 0) + 1
        sess.frames = sess.frames + 1
        sess.sumMs = sess.sumMs + ms
        if ms > sess.maxMs then sess.maxMs = ms end
    end

    -- Delayed addon-memory scan after a hitch. The scan is done inside this
    -- frame and the next frames are hidden from detection (Suppress).
    local due = state.nextMemScanAt
    if due and now >= due and not inGrace then
        state.nextMemScanAt = nil
        if type(UpdateAddOnMemoryUsage) == "function" and state.memScanFailed ~= true then
            if ns.Detector and ns.Detector.Suppress then ns.Detector:Suppress(MEM_SUPPRESS_SEC) end
            self:ScanAddonMemory("post-spike", MEM_MIN_GAP_SEC)
        end
    end
end

function T:NoteHitch(rec)
    local sess = state.session
    if sess and rec then
        sess.hitchCount = (sess.hitchCount or 0) + 1
        local ms = rec.ms or 0
        if ms > (sess.worstMs or 0) then sess.worstMs = ms end
    end
    if DB.settings.monitoring == false then return end
    local now = GetTime()
    local due = now + MEM_POST_SPIKE_SEC
    if state.lastScanAt then
        local minDue = state.lastScanAt + MEM_MIN_GAP_SEC
        if due < minDue then due = minDue end
    end
    if not state.nextMemScanAt or due < state.nextMemScanAt then
        state.nextMemScanAt = due
    end
end

-- ---------------------------------------------------------------------------
-- Addon memory scan + growth between scans
-- ---------------------------------------------------------------------------
function T:ScanAddonMemory(reason, minGap)
    if type(UpdateAddOnMemoryUsage) ~= "function" or type(GetAddOnMemoryUsage) ~= "function" then
        state.memScanFailed = true
        return false, "addon memory API not available"
    end
    if state.memScanFailed == true and reason == "loading screen" then
        return false, "failed before on this client"
    end
    local now = GetTime()
    if minGap and state.lastScanAt and (now - state.lastScanAt) < minGap then
        return false, "minimum gap between scans not reached"
    end
    if ns.Detector and ns.Detector.Suppress then ns.Detector:Suppress(MEM_SUPPRESS_SEC) end

    local ok = pcall(UpdateAddOnMemoryUsage)
    if not ok then
        state.memScanFailed = true
        return false, "UpdateAddOnMemoryUsage failed"
    end
    state.memScanFailed = false
    state.lastScanAt = now

    local addons, total = {}, 0
    local C = rawget(_G, "C_AddOns")
    if type(C) == "table" and type(C.GetNumAddOns) == "function" and type(C.GetAddOnInfo) == "function" then
        local okN, n = pcall(C.GetNumAddOns)
        if okN and type(n) == "number" then
            for i = 1, n do
                local okI, name = pcall(C.GetAddOnInfo, i)
                if okI and type(name) == "string" and name ~= "" then
                    if loadedAddon(C, i, name) then
                        local okM, kb = pcall(GetAddOnMemoryUsage, name)
                        if okM and type(kb) == "number" then
                            addons[name] = kb
                            total = total + kb
                            if name ~= ns.ADDON then
                                pcall(DB.RecordMemory, DB, name, kb)
                            end
                        end
                    end
                end
            end
        end
    end

    local wall = time()
    local prev = DB.data.memScan
    if type(prev) == "table" and type(prev.addons) == "table" and prev.t then
        local growers = {}
        for name, kb in pairs(addons) do
            local before = prev.addons[name]
            local delta
            if type(before) == "number" then delta = kb - before else delta = kb end
            if delta and delta > 0.5 then
                growers[#growers + 1] = { name = name, kb = round(delta, 1) }
            end
        end
        tsort(growers, function(a, b)
            if a.kb == b.kb then return a.name < b.name end
            return a.kb > b.kb
        end)
        local top = {}
        for k = 1, min(5, #growers) do top[k] = growers[k] end
        local window = wall - (prev.t or wall)
        if window > 0 then
            DB.data.memGrowth = {
                t            = wall,
                windowSec    = round(window, 1),
                totalDeltaKB = round(total - (prev.total or total), 1),
                nowTotalKB   = round(total, 1),
                growers      = top,
            }
        end
    end
    DB.data.memScan = { t = wall, total = round(total, 1), addons = addons }
    return true, DB.data.memGrowth
end

-- ---------------------------------------------------------------------------
-- GC totals and per-addon time over stored hitch frames
-- ---------------------------------------------------------------------------
function T:GetGcSummary()
    local t = DB.data and DB.data.totals or {}
    local steps, largest, total = t.gcSteps or 0, t.gcLargestKB or 0, t.gcFallKB or 0
    if steps == 0 then
        -- Saves written before the lifetime counters existed: use the stored log.
        local log = DB.data and DB.data.log or {}
        for i = 1, #log do
            local g = log[i].gcFallKB or 0
            if g > 0 then
                steps = steps + 1
                total = total + g
                if g > largest then largest = g end
            end
        end
    end
    return { steps = steps, largestKB = largest, totalKB = total }
end

-- Each addon's time summed over the stored hitch log. Only the top addons per
-- frame are stored, so these are lower bounds.
function T:GetAddonShareSummary()
    local log = DB.data and DB.data.log or {}
    local addons, frames, frameMsTotal, addonTotal = {}, 0, 0, 0
    for i = 1, #log do
        local r = log[i]
        local ms = r.ms or 0
        local addonMs = r.addonMs or 0
        if addonMs > ms then addonMs = ms end
        frames = frames + 1
        frameMsTotal = frameMsTotal + ms
        addonTotal = addonTotal + addonMs
        local listed = 0
        local su = r.suspects
        if type(su) == "table" then
            for j = 1, #su do
                local name, m = su[j].name, su[j].ms or 0
                if type(name) == "string" and m > 0 then
                    listed = listed + m
                    local a = addons[name]
                    if not a then a = { ms = 0, n = 0 }; addons[name] = a end
                    a.ms = a.ms + m
                    a.n = a.n + 1
                end
            end
        end
        -- Named by click: the whole frame was charged to that addon.
        if r.isAddon and r.byClick and r.culprit and r.culprit ~= ns.SHARED_KEY and listed <= 0 then
            local a = addons[r.culprit]
            if not a then a = { ms = 0, n = 0 }; addons[r.culprit] = a end
            a.ms = a.ms + ms
            a.n = a.n + 1
            listed = ms
        end
        if addonMs - listed > 0.5 then
            local o = addons["@other"]
            if not o then o = { ms = 0, n = 0, other = true }; addons["@other"] = o end
            o.ms = o.ms + (addonMs - listed)
            o.n = o.n + 1
        end
    end

    local rows = {}
    for name, a in pairs(addons) do
        rows[#rows + 1] = { name = name, ms = a.ms, n = a.n, other = a.other }
    end
    tsort(rows, function(a, b)
        if a.ms == b.ms then return a.name < b.name end
        return a.ms > b.ms
    end)

    local top, otherMs = {}, 0
    for i = 1, #rows do
        local r = rows[i]
        if r.other or #top >= MAX_SHARE_ADDONS then
            otherMs = otherMs + r.ms
        else
            top[#top + 1] = r
        end
    end
    local gameMs = frameMsTotal - addonTotal
    if gameMs < 0 then gameMs = 0 end
    return {
        frames   = frames,
        frameMs  = frameMsTotal,
        addonMs  = addonTotal,
        otherMs  = otherMs,
        gameMs   = gameMs,
        rows     = top,
    }
end

-- ---------------------------------------------------------------------------
-- Incidents: hitches whose gap to the previous hitch is <= CLUSTER_GAP_SEC
-- belong to one incident. Built live from the stored hitch log.
-- ---------------------------------------------------------------------------
function T:GetIncidents()
    local log = DB.data and DB.data.log or {}
    local out = {}
    local prev, cur
    for i = 1, #log do
        local r = log[i]
        local gap = (prev and type(r.t) == "number" and type(prev.t) == "number") and (r.t - prev.t) or nil
        if cur and gap and gap >= 0 and gap <= CLUSTER_GAP_SEC then
            cur.spikes[#cur.spikes + 1] = r
            cur.count = cur.count + 1
            cur.lastT = r.t
            if (r.ms or 0) > (cur.worst.ms or 0) then cur.worst = r end
        else
            cur = { spikes = { r }, count = 1, firstT = r.t, lastT = r.t, worst = r }
            out[#out + 1] = cur
        end
        prev = r
    end
    for i = 1, #out do out[i].id = i end
    return out
end

-- History cleared: drop the active session and start a fresh one.
function T:AfterClear()
    state.session = nil
    state.nextMemScanAt = nil
    state.lastScanAt = nil
    state.memScanFailed = nil
    if DB.settings and DB.settings.monitoring ~= false then
        self:StartSession("history cleared")
    end
end
