-- WildCity Adaptive Graphics - Adaptive mode (from WoW Forever Adaptive Graphics 1.0.4, used with permission)
-- Samples the frame rate once a second and fine-tunes the ACTIVE situation profile one whole
-- quality level at a time: one level down after sustained low FPS, one level back up after
-- sustained headroom. Never above the profile, never in combat (queued), never while loading,
-- flying, on a flight path, just after a zone change, or while the game is in the background.
-- Every step down is a probe: if it does not raise FPS meaningfully, the situation is CPU-limited.
-- The step is reverted, settings are held, and the FPS target for that situation is lowered to
-- what the PC can actually hold, so Adaptive does not chase an unreachable target.

local ADDON_NAME, ns = ...
local FT = ns.FT
if not FT then return end

local GREY = "|cffa0a0a0"
local GOLD = "|cffe6b422"
local R = "|r"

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
    maxDown         = 4,     -- whole levels Adaptive may lower below the profile
    maxDownPerVisit = 2,     -- step-downs allowed between zone changes
    zoneIgnore      = 15,    -- seconds ignored after a zone change, loading screen or profile apply
    settleSec       = 6,     -- after a step, wait this long ...
    probeWindow     = 20,    -- ... then measure this long to see whether the step helped
    probeGain       = 0.04,  -- less than +4% FPS = the step did not help (CPU-limited)
    gapSec          = 2.5,   -- a gap this long between samples (pause, alt-tab, hitch) restarts the window
    bgTol           = 2,     -- FPS within this of the background cap, held steady, means "game in background"
}
FT.ADAPT.maxDepth = FT.ADAPT.maxDown

-------------------------------------------------------------------------------
-- Pure logic (testable)
-------------------------------------------------------------------------------
-- Values for the profile at a number of whole levels below it. The frame controls and the
-- player's custom values for this situation always stay as they are.
function FT.AdaptValues(profile, depth, hw)
    depth = math.max(0, tonumber(depth) or 0)
    local lv = FT.LevelValues(profile.level - depth, hw, profile.id)
    local out = {}
    for _, c in ipairs(FT.CVARS) do
        local k = c.key
        local v = lv[k]
        if v == nil then v = profile.values[k] end
        if v ~= nil and not FT.IsIgnored(k) then out[k] = v end
    end
    for _, k in ipairs({ "useTargetFPS", "useMaxFPS", "maxFPS", "vsync" }) do
        if profile.values[k] ~= nil then out[k] = profile.values[k] end
    end
    local custom = FT.db and FT.db.custom and FT.db.custom[profile.id]
    if type(custom) == "table" then
        for k, val in pairs(custom) do if not FT.IsIgnored(k) then out[k] = val end end
    end
    -- WildCity's optional extra savings (shadows, spell effects, friendly nameplates) stay in
    -- force at every level of the Major City situation.
    if FT.ExtraOverrides then
        for k, val in pairs(FT.ExtraOverrides(profile.id)) do out[k] = val end
    end
    return out
end

local function changedKeys(a, b)
    local changed = {}
    for _, c in ipairs(FT.CVARS) do
        local k = c.key
        if a[k] ~= nil and not FT.Same(a[k], b[k]) then changed[#changed + 1] = k end
    end
    return changed
end

-- Next depth in a direction (+1 = one level lower, -1 = one level back toward the profile)
-- that changes something.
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

local function sitName(id)
    local s = id and FT.SIT_BY_ID[id]
    return s and s.name or tostring(id)
end

-- FPS target for a situation: the profile target, or the lower target learned when the PC
-- could not reach it (CPU-limited).
function FT.AdaptTarget(id)
    local db = FT.db
    if not (db and id) then return nil end
    local p = FT.profiles and FT.profiles[id]
    if not p then return nil end
    local t = db.adaptTargets and tonumber(db.adaptTargets[id])
    if t and t > 0 and t < p.target then return math.floor(t) end
    return p.target
end

local function persist()
    if FT.db then FT.db.adapt = { sit = st.sit, depth = st.depth } end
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
        FT.Log("Adaptive: new profile applied, level reset to the profile (was " .. prev .. " level(s) below).", "detail")
    end
end

function FT.AdaptiveOnRestore()
    st.sit = nil; st.depth = 0; st.samples = {}; st.pending = nil; st.probe = nil; st.foreign = false
    persist()
end

function FT.AdaptResetLearning()
    if FT.db then
        FT.db.cpuLimited = {}
        FT.db.adaptTargets = {}
    end
    st.samples = {}; st.probe = nil
    st.lastChange = now()
    FT.Log("Adaptive learning reset: CPU-limited flags and lowered FPS targets cleared. Adaptive may lower or raise whole levels again.", "user")
    if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

-- Move to an exact depth (down = lower level, up = toward the profile). why = "step" | "revert".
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
    -- Write the whole level, not only the keys that differ from the previous level. Changing the
    -- base preset makes the client rewrite several sliders, so a partial write would leave half
    -- the settings at the preset's values.
    local apply = {}
    for k, v in pairs(vals) do
        if not FT.IsIgnored(k) and FT.GetCVar(k) ~= nil then apply[k] = v end
    end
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
        local toLevel = p.level - target
        if why == "revert" then
            st.sum.reverts = st.sum.reverts + 1
            st.lastMsg = "reverted to level " .. toLevel .. "/10"
        elseif dir == "down" then
            st.visitDowns = st.visitDowns + 1
            st.sum.downs = st.sum.downs + 1
            st.probe = { start = tn, before = avgBefore or 0, from = from, to = target, sit = id,
                fromLevel = p.level - from, toLevel = toLevel }
            st.lastMsg = "lowered to level " .. toLevel .. "/10"
            FT.Log(string.format("Adaptive: FPS %d is below the %d target. Stepped down from level %d to level %d/10.",
                math.floor((avgBefore or 0) + 0.5), FT.AdaptTarget(id) or p.target, p.level - from, toLevel), "detail")
        else
            st.sum.ups = st.sum.ups + 1
            st.lastMsg = "raised to level " .. toLevel .. "/10"
            FT.Log(string.format("Adaptive: steady headroom over the %d target. Stepped up to level %d/10.",
                FT.AdaptTarget(id) or p.target, toLevel), "detail")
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
        db.adaptTargets = db.adaptTargets or {}
        local p = FT.profiles and FT.profiles[pr.sit]
        local ceiling = math.max(pr.before or 0, after)
        local newTarget = math.max(30, math.floor(ceiling * 0.95 + 0.5))
        if p and newTarget >= p.target then newTarget = p.target end
        if p then db.adaptTargets[pr.sit] = newTarget end
        db.cpuLimited[pr.sit] = { time = time and time() or 0, before = pr.before, after = after, gain = gain,
            level = pr.fromLevel, target = newTarget }
        st.sum.cpu = true
        FT.Log(string.format("Adaptive: level %d -> %d changed FPS from %.0f to %.0f (%+.1f%%). Graphics are not the limit, so %s looks CPU-limited. Step reverted; settings stay at level %d/10 and the target is now %d FPS. Use Reset Adaptive learning to try again.",
            pr.fromLevel, pr.toLevel, pr.before, after, gain * 100, sitName(pr.sit), pr.fromLevel,
            (FT.AdaptTarget(pr.sit) or newTarget)), "detail")
        stepTo(pr.from, "up", t, "revert")
    else
        FT.Log(string.format("Adaptive: the step helped (%.0f -> %.0f FPS, %+.1f%%). Level %d/10 now.",
            pr.before, after, gain * 100, pr.toLevel), "detail")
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
                FT.Log("Adaptive: level synced to match the live settings (" .. found .. " level(s) below the profile).", "detail")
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

    -- CPU-limited: settings were proven not to be the cause. Hold the current level.
    if db.cpuLimited and db.cpuLimited[id] then st.sum.cpu = true; return end

    local dir, reason, avg = FT.AdaptDecide(st, t, FT.AdaptTarget(id) or p.target)
    if not dir then return end
    local target
    if dir == "down" then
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
            txt = string.format("Adaptive: %s at level %d/10 (from %d)", sitName(st.sit), p.level - st.depth, p.level)
        else
            txt = string.format("Adaptive: %s kept at level %d", sitName(st.sit), p.level)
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
        FT.Log("Adaptive mode on. It fine-tunes the active profile from live FPS in whole levels: never above the profile, never in combat, never while loading or in flight.", "user")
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
    local p = FT.profiles and FT.profiles[id]
    local depth = (st.sit == id) and (st.depth or 0) or 0
    local target = FT.AdaptTarget and FT.AdaptTarget(id) or (p and p.target)
    local limited = db.cpuLimited and db.cpuLimited[id]
    if p then
        local state = "at level " .. p.level .. "/10"
        if depth > 0 then
            state = "level " .. (p.level - depth) .. "/10, " .. depth .. " below the profile"
        end
        line = line .. (target and (state .. ", target " .. target .. " FPS") or state)
        if limited and target and target < p.target then
            line = line .. " (profile target " .. p.target .. ")"
        end
    else
        line = line .. "at full profile"
    end
    if limited then
        line = line .. "\n  CPU-limited here: slowing graphics down did not raise FPS, so settings are held"
    end
    if st.foreign then line = line .. "\n  paused: settings were changed outside the addon"
    elseif st.pauseReason and not limited then line = line .. "\n  paused: " .. st.pauseReason end
    if st.probe then line = line .. "\n  checking whether the last level change helped" end
    if st.pending then line = line .. "\n  change queued until combat ends" end
    if st.lastMsg then line = line .. "\n  last: " .. st.lastMsg end
    return line
end

-- Restore persisted depth after a reload (live values are already the adapted ones).
function FT.AdaptiveInit()
    local db = FT.db
    if not db then return end
    db.cpuLimited = db.cpuLimited or {}
    db.adaptTargets = db.adaptTargets or {}
    if type(db.adapt) == "table" and db.adapt.sit and db.adapt.sit == db.activeSituation then
        st.sit = db.adapt.sit
        st.depth = math.min(tonumber(db.adapt.depth) or 0, FT.ADAPT.maxDepth)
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
