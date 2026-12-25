-- WildCity Adaptive Graphics - Adaptive mode (from WoW Forever Adaptive Graphics 1.0.4, used with permission)
-- Samples the frame rate once a second and fine-tunes the heaviest settings of the ACTIVE
-- situation profile: one notch down after sustained low FPS, one notch back up after sustained
-- headroom. Never above the profile, never in combat (queued), never while loading, flying,
-- on a flight path, just after a zone change, or while the game is in the background.
-- Every step down is a probe: if it does not raise FPS meaningfully the situation is CPU-limited,
-- the step is reverted and no further graphics steps are taken there.

local ADDON_NAME, ns = ...
local FT = ns.FT
if not FT then return end

local GREY = "|cffa0a0a0"
local GOLD = "|cffe6b422"
local R = "|r"

-- Order in which settings give way (one notch each, heaviest first).
FT.ADAPT_GROUPS = {
    { id = "shadow",   name = "Shadows",           keys = { "graphicsShadowQuality" } },
    { id = "clutter",  name = "Ground clutter",    keys = { "groundEffectDensity", "groundEffectDist", "groundEffectFade", "graphicsGroundClutter" } },
    { id = "view",     name = "View distance",     keys = { "graphicsViewDistance", "terrainLodDist" } },
    { id = "ssao",     name = "Ambient occlusion", keys = { "graphicsSSAO" } },
    { id = "particle", name = "Particles",         keys = { "graphicsParticleDensity" } },
}

FT.ADAPT = {
    sampleSec       = 1,     -- one FPS sample per second
    downWindow      = 25,    -- seconds of sustained low FPS before stepping down
    downFrac        = 0.92,  -- window average must be below 92% of target ...
    downShare       = 0.80,  -- ... and 80% of samples below target
    upWindow        = 45,    -- seconds of sustained headroom before stepping up
    upFrac          = 1.30,  -- window average at least 130% of target ...
    upMinFrac       = 1.10,  -- ... and the worst sample at least 110% of target
    cooldown        = 45,    -- seconds after any change (or profile apply) before judging again
    flipWindow      = 120,   -- a step down this soon after a step up ...
    flipLock        = 300,   -- ... blocks further step-ups for this long
    rounds          = 1,     -- each group can drop at most this many notches (so at most 5 steps in total)
    maxDownPerVisit = 3,     -- step-downs allowed between zone changes
    zoneIgnore      = 15,    -- seconds ignored after a zone change, loading screen or profile apply
    settleSec       = 6,     -- after a step, wait this long ...
    probeWindow     = 20,    -- ... then measure this long to see whether the step helped
    probeGain       = 0.04,  -- less than +4% FPS = the step did not help (CPU-limited)
    gapSec          = 2.5,   -- a gap this long between samples (pause, alt-tab, hitch) restarts the window
    bgTol           = 2,     -- FPS within this of the background cap, held steady, means "game in background"
}
FT.ADAPT.maxDepth = #FT.ADAPT_GROUPS * FT.ADAPT.rounds

-------------------------------------------------------------------------------
-- Pure logic (testable)
-------------------------------------------------------------------------------
-- Values for the adaptive keys at a given depth. Never above the profile's own values.
function FT.AdaptValues(profile, depth, hw)
    local groups = FT.ADAPT_GROUPS
    local notches = {}
    for i = 1, depth do
        local g = groups[((i - 1) % #groups) + 1]
        notches[g.id] = (notches[g.id] or 0) + 1
    end
    local out = {}
    for _, g in ipairs(groups) do
        local n = notches[g.id] or 0
        local lv = n > 0 and FT.LevelValues(profile.level - n, hw, profile.id) or nil
        for _, k in ipairs(g.keys) do
            local pv = tonumber(profile.values[k])
            if pv and not (FT.IsIgnored and FT.IsIgnored(k)) then
                local v = lv and tonumber(lv[k])
                out[k] = (v and v < pv) and v or pv
            end
        end
    end
    return out
end

local function changedKeys(a, b)
    local changed = {}
    for _, g in ipairs(FT.ADAPT_GROUPS) do
        for _, k in ipairs(g.keys) do
            if a[k] ~= nil and not FT.Same(a[k], b[k]) then changed[#changed + 1] = k end
        end
    end
    return changed
end

-- Next depth in a direction (+1 = lower quality, -1 = back toward the profile) that changes something.
function FT.AdaptNext(profile, depth, dir, hw)
    local cur = FT.AdaptValues(profile, depth, hw)
    local d = depth
    while true do
        d = d + dir
        if d < 0 or d > FT.ADAPT.maxDepth then return nil end
        local v = FT.AdaptValues(profile, d, hw)
        local changed = changedKeys(v, cur)
        if #changed > 0 then return d, v, changed, cur end
    end
end

-- st = { samples = {{t, fps}}, depth, lastChange, lastDir, lastUpTime, upLockUntil }
-- Returns "down" or "up" (+ reason, window average) or nil (+ reason).
function FT.AdaptDecide(st, now, target)
    local A = FT.ADAPT
    target = tonumber(target)
    if not target or target <= 0 then return nil, "no target" end
    if st.lastChange and now - st.lastChange < A.cooldown then return nil, "cooldown" end
    local s = st.samples
    local n = #s
    if n == 0 then return nil, "no samples" end
    local function window(sec)
        local from = now - sec
        local cnt, sum, below, minv = 0, 0, 0, math.huge
        for i = n, 1, -1 do
            local x = s[i]
            if x.t < from then break end
            cnt = cnt + 1; sum = sum + x.fps
            if x.fps < target then below = below + 1 end
            if x.fps < minv then minv = x.fps end
        end
        local full = s[1].t <= from + A.sampleSec   -- we have been watching for the whole window
        return cnt, cnt > 0 and sum / cnt or 0, below, minv, full
    end
    local cnt, avg, below, _, full = window(A.downWindow)
    if full and cnt >= A.downWindow * 0.6 and avg < target * A.downFrac and below >= cnt * A.downShare then
        if (st.depth or 0) < A.maxDepth then return "down", "avg " .. math.floor(avg + 0.5), avg end
        return nil, "at floor"
    end
    if (st.depth or 0) > 0 and now >= (st.upLockUntil or 0) then
        local c2, avg2, _, min2, full2 = window(A.upWindow)
        if full2 and c2 >= A.upWindow * 0.6 and avg2 >= target * A.upFrac and min2 >= target * A.upMinFrac then
            return "up", "avg " .. math.floor(avg2 + 0.5), avg2
        end
    end
    return nil, "steady"
end

function FT.AdaptRecord(st, now, dir)
    local A = FT.ADAPT
    if dir == "down" and st.lastDir == "up" and st.lastUpTime and now - st.lastUpTime < A.flipWindow then
        st.upLockUntil = now + A.flipLock
    end
    if dir == "up" then st.lastUpTime = now end
    st.lastDir = dir
    st.lastChange = now
    st.samples = {}
end

-------------------------------------------------------------------------------
-- Runtime driver
-------------------------------------------------------------------------------
local st = { depth = 0, samples = {}, visitDowns = 0, sum = { downs = 0, ups = 0, reverts = 0 } }
FT.adapt = st

local function now()
    if GetTime then return GetTime() end
    if GetTimePreciseSec then return GetTimePreciseSec() end
    return time and time() or 0
end
FT.AdaptNow = now

local function groupNames(keys)
    local names, seen = {}, {}
    for _, k in ipairs(keys) do
        local nm = k
        for _, g in ipairs(FT.ADAPT_GROUPS) do for _, gk in ipairs(g.keys) do if gk == k then nm = g.name end end end
        if not seen[nm] then seen[nm] = true; names[#names + 1] = nm end
    end
    return table.concat(names, ", ")
end

local function persist()
    if FT.db then FT.db.adapt = { sit = st.sit, depth = st.depth } end
end

local function sitName(id)
    local s = id and FT.SIT_BY_ID[id]
    return s and s.name or tostring(id)
end

local function adjustedOf(id)
    local last = FT.db and FT.db.lastApply
    if last and last.sit == id and type(last.adjusted) == "table" then return last.adjusted end
    return nil
end

-- Does the live game match what this step should look like?
local function liveMatchesDepth(p, d)
    local vals = FT.AdaptValues(p, d, FT.hw)
    local adj = adjustedOf(p.id)
    for k, v in pairs(vals) do
        local want = (adj and adj[k] ~= nil) and adj[k] or v
        local live = FT.GetCVar(k)
        if live ~= nil and not FT.Same(live, want) then return false end
    end
    return true
end

-- A full profile was just applied: start fresh at the profile.
function FT.AdaptiveOnProfileApplied(id, t, quiet)
    local prev = st.depth or 0
    st.sit = id; st.depth = 0; st.samples = {}; st.pending = nil; st.probe = nil; st.foreign = false
    st.visitDowns = 0; st.upLockUntil = nil; st.busy = false
    local tt = t or now()
    st.lastChange = tt
    st.ignoreUntil = tt + FT.ADAPT.zoneIgnore
    st.lastMsg = nil
    persist()
    if not quiet and prev > 0 then
        FT.Log("Adaptive: new profile applied, step reset to 0 (was step " .. prev .. "/" .. FT.ADAPT.maxDepth .. ").", "detail")
    end
end

function FT.AdaptiveOnRestore()
    st.sit = nil; st.depth = 0; st.samples = {}; st.pending = nil; st.probe = nil; st.foreign = false
    persist()
end

function FT.AdaptResetLearning()
    if FT.db then FT.db.cpuLimited = {} end
    st.samples = {}; st.probe = nil
    FT.Log("Adaptive learning reset: CPU-limited flags cleared. Adaptive may lower settings again if FPS stays below target.", "user")
    if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

-- Move to an exact depth (down = lower quality, up = toward the profile). why = "step" | "revert".
local function stepTo(target, dir, t, why, avgBefore)
    local db = FT.db
    local id = db and db.activeSituation
    local p = id and FT.profiles and FT.profiles[id]
    if not p then return end
    local from = st.depth
    local cur = FT.AdaptValues(p, from, FT.hw)
    local vals = FT.AdaptValues(p, target, FT.hw)
    local changed = changedKeys(vals, cur)
    if #changed == 0 then
        st.depth = target; st.lastChange = t; st.samples = {}; persist()
        return
    end
    local apply = {}
    for _, k in ipairs(changed) do apply[k] = vals[k] end
    local last = db.lastApply
    if last and type(last.adjusted) == "table" then for k in pairs(apply) do last.adjusted[k] = nil end end
    st.busy = true
    FT.ApplyValues(apply, "Adaptive", function(res)
        st.busy = false
        if res.blocked then
            st.pending = { dir = dir, target = target, why = why, avg = avgBefore }
            return
        end
        local tn = now()
        st.depth = target
        FT.AdaptRecord(st, tn, dir)
        persist()
        local lastNow = db.lastApply
        if lastNow and lastNow.sit == id then
            lastNow.adjusted = lastNow.adjusted or {}
            for k, a in pairs(res.adjusted) do lastNow.adjusted[k] = a.got end
            if lastNow.readback then for k in pairs(apply) do lastNow.readback[k] = FT.GetCVar(k) end end
        end
        local k1 = changed[1]
        local what = groupNames(changed) .. " " .. tostring(cur[k1]) .. " -> " .. tostring(vals[k1])
        if why == "revert" then
            st.sum.reverts = st.sum.reverts + 1
            st.lastMsg = "reverted " .. what
        elseif dir == "down" then
            st.visitDowns = st.visitDowns + 1
            st.sum.downs = st.sum.downs + 1
            st.probe = { start = tn, before = avgBefore or 0, from = from, to = target, sit = id, what = what }
            st.lastMsg = "lowered " .. what
            FT.Log(string.format("Adaptive step %d/%d: FPS %d is below the %d target, lowered %s.", target, FT.ADAPT.maxDepth,
                math.floor((avgBefore or 0) + 0.5), p.target, what), "detail")
        else
            st.sum.ups = st.sum.ups + 1
            st.lastMsg = "raised " .. what
            FT.Log(string.format("Adaptive step %d/%d: steady headroom over the %d target, raised %s.", target, FT.ADAPT.maxDepth, p.target, what), "detail")
        end
        if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
    end)
end

local function evaluateProbe(t)
    local A = FT.ADAPT
    local pr = st.probe
    local from = pr.start + A.settleSec
    if t < from + A.probeWindow then return end
    local cnt, sum = 0, 0
    for _, x in ipairs(st.samples) do if x.t >= from then cnt = cnt + 1; sum = sum + x.fps end end
    if cnt < A.probeWindow * 0.6 then
        if t > pr.start + 240 then st.probe = nil end   -- never got a clean measurement; give up quietly
        return
    end
    local after = sum / cnt
    local gain = pr.before > 0 and (after / pr.before - 1) or 0
    st.probe = nil
    if gain < A.probeGain then
        local db = FT.db
        db.cpuLimited = db.cpuLimited or {}
        db.cpuLimited[pr.sit] = { time = time and time() or 0, before = pr.before, after = after, gain = gain }
        st.sum.cpu = true
        FT.Log(string.format("Adaptive: lowering %s changed FPS from %.0f to %.0f (%+.1f%%). That is not a graphics limit, so %s looks CPU-limited here. Step reverted; Adaptive will stop lowering settings for this situation.",
            pr.what, pr.before, after, gain * 100, sitName(pr.sit)), "detail")
        stepTo(pr.from, "up", t, "revert")
    else
        FT.Log(string.format("Adaptive: the step helped (%.0f -> %.0f FPS, %+.1f%%).", pr.before, after, gain * 100), "detail")
    end
end

-- Why sampling should pause right now (nil = sample normally)
local function pauseReason(t, fps)
    local A = FT.ADAPT
    if st.loading then return "loading screen" end
    if t < (st.ignoreUntil or 0) then return "settling after a zone change" end
    if UnitOnTaxi then
        local ok, on = pcall(UnitOnTaxi, "player")
        if ok and on then return "flight path" end
    end
    if IsFlying then
        local ok, on = pcall(IsFlying)
        if ok and on then return "flying" end
    end
    -- Background: the client caps FPS at maxFPSBk (30 by default), flat and steady.
    local bk = tonumber(FT.GetCVar("maxFPSBk")) or 30
    local p = FT.profiles and FT.db and FT.profiles[FT.db.activeSituation]
    if p and fps <= bk + A.bgTol and p.target > bk * 1.4 then
        st.bgRun = (st.bgRun or 0) + 1
    else
        st.bgRun = 0
    end
    if st.bgRun >= 2 then return "game in background" end
    return nil
end

-- One FPS sample. Safe to call any time; does nothing unless Adaptive mode is on.
function FT.AdaptTick(t, fps)
    local db = FT.db
    if not (db and db.enabled) then return end
    if not db.adaptive then return end
    local A = FT.ADAPT
    local id = db.activeSituation
    local p = id and FT.profiles and FT.profiles[id]
    if st.lastTick and t - st.lastTick > A.gapSec then
        st.samples = {}
        st.ignoreUntil = math.max(st.ignoreUntil or 0, t + 5)
    end
    st.lastTick = t
    if not p or id == "screenshot" then st.pauseReason = nil; return end
    if FT.applying or st.busy then return end
    if FT.bench and FT.bench.running then st.samples = {}; st.pauseReason = "benchmark"; return end
    if st.sit ~= id then st.sit = id; st.depth = 0; st.samples = {}; st.probe = nil; persist() end
    fps = tonumber(fps)
    if not fps or fps <= 0 then return end

    -- Keep the step counter honest: it must describe what is really set.
    if t >= (st.nextSync or 0) then
        st.nextSync = t + 5
        if liveMatchesDepth(p, st.depth) then
            if st.foreign then st.foreign = false end
        else
            local found
            for d = 0, A.maxDepth do if liveMatchesDepth(p, d) then found = d; break end end
            if found then
                st.depth = found; st.foreign = false; persist()
                FT.Log("Adaptive: step counter synced to " .. found .. " to match the live settings.", "detail")
            elseif not st.foreign then
                st.foreign = true
                FT.Log("Adaptive paused: live graphics settings no longer match the profile (changed in Options or by the game). Re-apply a profile to resume.", "detail")
            end
        end
    end
    if st.foreign then st.pauseReason = "settings changed outside the addon"; return end

    local why = pauseReason(t, fps)
    st.pauseReason = why
    if why then st.samples = {}; return end

    local s = st.samples
    s[#s + 1] = { t = t, fps = fps }
    local keepFrom = t - (A.upWindow + 5)
    while s[1] and s[1].t < keepFrom do table.remove(s, 1) end

    if st.probe then evaluateProbe(t); if st.probe then return end end
    if st.pending then return end

    local dir, reason, avg = FT.AdaptDecide(st, t, p.target)
    if not dir then return end
    local limited = db.cpuLimited and db.cpuLimited[id]
    local target
    if dir == "down" then
        if limited then st.sum.cpu = true; return end
        if st.visitDowns >= A.maxDownPerVisit then return end
        target = FT.AdaptNext(p, st.depth, 1, FT.hw)
    else
        target = FT.AdaptNext(p, st.depth, -1, FT.hw)
    end
    if not target then return end
    if InCombatLockdown and InCombatLockdown() then
        st.pending = { dir = dir, target = target, why = "step", avg = avg }
        return
    end
    stepTo(target, dir, t, "step", avg)
end

function FT.AdaptiveOnCombatEnd()
    local pd = st.pending
    if not pd then return end
    st.pending = nil
    local db = FT.db
    if not (db and db.adaptive) or not db.activeSituation then return end
    st.samples = {}
    -- re-check that the queued step still makes sense
    if pd.dir == "down" and db.cpuLimited and db.cpuLimited[db.activeSituation] and pd.why ~= "revert" then return end
    stepTo(pd.target, pd.dir, now(), pd.why, pd.avg)
end

function FT.AdaptSummaryText()
    local s = st.sum
    local limited = FT.db and st.sit and FT.db.cpuLimited and FT.db.cpuLimited[st.sit]
    if not (s.downs > 0 or s.ups > 0 or s.reverts > 0 or s.cpu) then return nil end
    local p = st.sit and FT.profiles and FT.profiles[st.sit]
    local txt
    if p then
        if st.depth > 0 then
            txt = string.format("Adaptive: %s tuned %d -> %.1f", sitName(st.sit), p.level, p.level - st.depth / #FT.ADAPT_GROUPS)
        else
            txt = string.format("Adaptive: %s kept at %d", sitName(st.sit), p.level)
        end
    else
        txt = "Adaptive: tuned"
    end
    if limited or s.cpu then txt = txt .. " (CPU-limited)" end
    s.downs, s.ups, s.reverts, s.cpu = 0, 0, 0, false
    return txt
end

function FT.SetAdaptive(on)
    local db = FT.db
    db.adaptive = on and true or false
    st.samples = {}; st.pending = nil; st.lastChange = now()
    if on then
        FT.Log("Adaptive mode on. It fine-tunes the active profile from live FPS: never above the profile, never in combat, never while loading or in flight.", "user")
    else
        FT.Log("Adaptive mode off." .. (st.depth > 0 and " Current settings stay until you re-apply a profile." or ""), "user")
    end
    if FT.adaptFrame then if db.adaptive then FT.adaptFrame:Show() else FT.adaptFrame:Hide() end end
    if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

function FT.AdaptiveStatusLine()
    local db = FT.db
    if not (db and db.adaptive) then return GREY .. "Adaptive mode: off" .. R end
    local line = GOLD .. "Adaptive mode:" .. R .. "  on, "
    local id = db.activeSituation
    if not id then return line .. "waiting for a profile" end
    if id == "screenshot" then return line .. "paused for Screenshot / Max" end
    local limited = db.cpuLimited and db.cpuLimited[id]
    line = line .. (st.depth == 0 and "at full profile" or ("step " .. st.depth .. "/" .. FT.ADAPT.maxDepth .. " below profile"))
    if limited then line = line .. "\n  CPU-limited here: graphics changes did not raise FPS, so no more are made" end
    if st.foreign then line = line .. "\n  paused: settings were changed outside the addon"
    elseif st.pauseReason then line = line .. "\n  paused: " .. st.pauseReason end
    if st.probe then line = line .. "\n  checking whether the last step helped" end
    if st.pending then line = line .. "\n  change queued until combat ends" end
    if st.lastMsg then line = line .. "\n  last: " .. st.lastMsg end
    return line
end

-- Restore persisted depth after a reload (live values are already the adapted ones).
function FT.AdaptiveInit()
    local db = FT.db
    if not db then return end
    db.cpuLimited = db.cpuLimited or {}
    if type(db.adapt) == "table" and db.adapt.sit and db.adapt.sit == db.activeSituation then
        st.sit = db.adapt.sit; st.depth = tonumber(db.adapt.depth) or 0
    else
        st.sit = nil; st.depth = 0
    end
    st.samples = {}; st.pending = nil; st.probe = nil; st.foreign = false; st.busy = false; st.visitDowns = 0
    st.lastChange = now()
    st.ignoreUntil = now() + FT.ADAPT.zoneIgnore
    if FT.adaptFrame then if db.adaptive then FT.adaptFrame:Show() else FT.adaptFrame:Hide() end end
end

local function zoneReset()
    local t = now()
    st.samples = {}
    st.probe = nil
    st.visitDowns = 0
    st.ignoreUntil = math.max(st.ignoreUntil or 0, t + FT.ADAPT.zoneIgnore)
end
FT.AdaptZoneReset = zoneReset

local drv = CreateFrame("Frame")
FT.adaptFrame = drv
drv:Hide()
local acc = 0
drv:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < FT.ADAPT.sampleSec then return end
    acc = 0
    local fps
    if GetFramerate then fps = GetFramerate() end
    if not fps and GetFPS then fps = GetFPS() end
    FT.AdaptTick(now(), fps)
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "ZONE_CHANGED_NEW_AREA",
                      "LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if FT.db and FT.IsEnabled and FT.IsEnabled() then FT.AdaptiveInit() end
    elseif event == "PLAYER_LEAVING_WORLD" or event == "LOADING_SCREEN_ENABLED" then
        st.loading = true; st.samples = {}; st.probe = nil
    elseif event == "PLAYER_ENTERING_WORLD" or event == "LOADING_SCREEN_DISABLED" then
        st.loading = false; zoneReset()
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        zoneReset()
    end
end)
