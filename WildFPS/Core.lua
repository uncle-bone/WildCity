-- WildFPS - Core logic
-- Original code for World of Warcraft: Forever (interface 16001).
-- Hardware detection, situation profiles, apply/verify, snapshots, drift and benchmark math.
-- Writes CVars only on explicit user action (or when the user has switched auto-switching on).

local ADDON_NAME, ns = ...
ns = ns or {}
-- Loaded twice (should never happen)? Reuse the first instance and stop the other files from registering again.
if type(WFAdaptiveGraphics) == "table" and WFAdaptiveGraphics.coreLoaded then
    ns.FT = WFAdaptiveGraphics
    ns.dup = true
    return WFAdaptiveGraphics
end
local FT = {}
ns.FT = FT
WFAdaptiveGraphics = FT
FT.coreLoaded = true

FT.NAME = "WildFPS"
FT.VERSION = "2.0.0"
FT.PREFIX = "|cffe6b422WildFPS|r"

-------------------------------------------------------------------------------
-- Safe API wrappers (every client API is guarded; missing APIs degrade quietly)
-------------------------------------------------------------------------------
local function safecall(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

function FT.GetCVar(name)
    if C_CVar and C_CVar.GetCVar then
        local ok, v = safecall(C_CVar.GetCVar, name)
        if ok then return v end
    end
    return nil
end

function FT.GetCVarDefault(name)
    if C_CVar and C_CVar.GetCVarDefault then
        local ok, v = safecall(C_CVar.GetCVarDefault, name)
        if ok then return v end
    end
    return nil
end

function FT.SetCVar(name, value)
    if InCombatLockdown and InCombatLockdown() then return false, "combat" end
    if not (C_CVar and C_CVar.SetCVar) then return false, "no api" end
    local ok, res = safecall(C_CVar.SetCVar, name, tostring(value))
    if not ok then return false, "error" end
    return res ~= false
end

function FT.Print(msg)
    if FT.Log then return FT.Log(msg, "user") end
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(FT.PREFIX .. ": " .. tostring(msg))
    elseif print then
        print("WildFPS: " .. tostring(msg))
    end
end

local function After(sec, fn)
    if C_Timer and C_Timer.After then C_Timer.After(sec, fn) else fn() end
end
FT.After = After

local function round(x) return math.floor(x + 0.5) end
local function clamp(x, lo, hi) if x < lo then return lo elseif x > hi then return hi end return x end
FT.clamp = clamp

-------------------------------------------------------------------------------
-- Managed CVars. All names verified against the interface 16001 CVar list.
-- Deliberately NOT managed: refraction (client ignored it), raid spell density 2
-- (client reverted it), RenderScale above 1 (client caps at 100%).
-------------------------------------------------------------------------------
FT.CVARS = {
    -- key, label, min, max, step, group
    { key = "graphicsQuality",          label = "Base quality preset",   min = 0,  max = 9,    step = 1,  group = "Preset" },
    { key = "graphicsTextureResolution",label = "Texture resolution",    min = 0,  max = 2,    step = 1,  group = "Menu" },
    { key = "graphicsShadowQuality",    label = "Shadow quality",        min = 0,  max = 5,    step = 1,  group = "Menu" },
    { key = "graphicsLiquidDetail",     label = "Liquid detail",         min = 0,  max = 3,    step = 1,  group = "Menu" },
    { key = "graphicsPBRLiquidDetail",  label = "PBR water",             min = 0,  max = 2,    step = 1,  group = "Menu" },
    { key = "graphicsParticleDensity",  label = "Particle density",      min = 0,  max = 4,    step = 1,  group = "Menu" },
    { key = "graphicsSSAO",             label = "Ambient occlusion",     min = 0,  max = 4,    step = 1,  group = "Menu" },
    { key = "graphicsDepthEffects",     label = "Depth effects",         min = 0,  max = 3,    step = 1,  group = "Menu" },
    { key = "graphicsComputeEffects",   label = "Compute effects",       min = 0,  max = 4,    step = 1,  group = "Menu" },
    { key = "graphicsLightMode",        label = "Lighting quality",      min = 0,  max = 3,    step = 1,  group = "Menu" },
    { key = "graphicsSpellDensity",     label = "Spell density",         min = 0,  max = 2,    step = 1,  group = "Menu" },
    { key = "graphicsProjectedTextures",label = "Projected textures",    min = 0,  max = 1,    step = 1,  group = "Menu" },
    { key = "graphicsViewDistance",     label = "View distance",         min = 0,  max = 9,    step = 1,  group = "Menu" },
    { key = "graphicsEnvironmentDetail",label = "Environment detail",    min = 0,  max = 9,    step = 1,  group = "Menu" },
    { key = "graphicsGroundClutter",    label = "Ground clutter",        min = 0,  max = 9,    step = 1,  group = "Menu" },
    { key = "groundEffectDensity",      label = "Grass density",         min = 16, max = 256,  step = 8,  group = "Advanced" },
    { key = "groundEffectDist",         label = "Grass distance",        min = 40, max = 500,  step = 10, group = "Advanced" },
    { key = "groundEffectFade",         label = "Grass fade",            min = 20, max = 400,  step = 10, group = "Advanced" },
    { key = "terrainLodDist",           label = "Terrain detail dist.",  min = 200,max = 1000, step = 50, group = "Advanced" },
    { key = "lodObjectFadeScale",       label = "Object LOD fade",       min = 50, max = 200,  step = 10, group = "Advanced" },
    { key = "lodObjectCullSize",        label = "Object cull size",      min = 6,  max = 30,   step = 1,  group = "Advanced" },
    { key = "doodadLodScale",           label = "Doodad LOD scale",      min = 50, max = 200,  step = 10, group = "Advanced" },
    { key = "ResampleAlwaysSharpen",    label = "Sharpening pass",       min = 0,  max = 1,    step = 1,  group = "Image" },
    { key = "ffxAntiAliasingMode",      label = "Anti-aliasing (4=CMAA2)",min = 0, max = 4,    step = 1,  group = "Image" },
    { key = "textureFilteringMode",     label = "Texture filtering (5=16x)",min = 0,max = 5,   step = 1,  group = "Image" },
    { key = "RenderScale",              label = "Render scale",          min = 1,  max = 1,    step = 1,  group = "Image" },
    { key = "useTargetFPS",             label = "Auto-degrade below target",min = 0,max = 1,   step = 1,  group = "Frame" },
    { key = "useMaxFPS",                label = "Frame cap enabled",     min = 0,  max = 1,    step = 1,  group = "Frame" },
    { key = "maxFPS",                   label = "Frame cap",             min = 30, max = 240,  step = 1,  group = "Frame" },
    { key = "vsync",                    label = "Vertical sync",         min = 0,  max = 1,    step = 1,  group = "Frame" },
}
FT.CVAR_BY_KEY = {}
for _, c in ipairs(FT.CVARS) do FT.CVAR_BY_KEY[c.key] = c end

-- The game's own Raid/Battleground slot (used only by "Write to game raid slot").
FT.RAID_SLOT = {
    graphicsQuality = "RAIDgraphicsQuality",
    graphicsTextureResolution = "raidGraphicsTextureResolution",
    graphicsShadowQuality = "raidGraphicsShadowQuality",
    graphicsLiquidDetail = "raidGraphicsLiquidDetail",
    graphicsPBRLiquidDetail = "raidGraphicsPBRLiquidDetail",
    graphicsParticleDensity = "raidGraphicsParticleDensity",
    graphicsSSAO = "raidGraphicsSSAO",
    graphicsDepthEffects = "raidGraphicsDepthEffects",
    graphicsComputeEffects = "raidGraphicsComputeEffects",
    graphicsLightMode = "raidGraphicsLightMode",
    graphicsSpellDensity = "raidGraphicsSpellDensity",
    graphicsProjectedTextures = "raidGraphicsProjectedTextures",
    graphicsViewDistance = "raidGraphicsViewDistance",
    graphicsEnvironmentDetail = "raidGraphicsEnvironmentDetail",
    graphicsGroundClutter = "raidGraphicsGroundClutter",
}

-------------------------------------------------------------------------------
-- Quality ladder: level 1 (lightest) .. 10 (everything at its maximum)
-------------------------------------------------------------------------------
local L = {
    graphicsQuality           = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 },
    graphicsTextureResolution = { 0, 1, 1, 2, 2, 2, 2, 2, 2, 2 },
    graphicsShadowQuality     = { 0, 1, 1, 2, 2, 3, 3, 4, 4, 5 },
    graphicsLiquidDetail      = { 0, 1, 1, 1, 2, 2, 2, 3, 3, 3 },
    graphicsPBRLiquidDetail   = { 0, 0, 0, 1, 1, 1, 1, 2, 2, 2 },
    graphicsParticleDensity   = { 0, 1, 1, 2, 2, 3, 3, 3, 4, 4 },
    graphicsSSAO              = { 0, 0, 1, 1, 2, 2, 3, 3, 4, 4 },
    graphicsDepthEffects      = { 0, 0, 1, 1, 2, 2, 2, 3, 3, 3 },
    graphicsComputeEffects    = { 0, 0, 1, 1, 2, 2, 3, 3, 4, 4 },
    graphicsLightMode         = { 1, 1, 1, 2, 2, 2, 2, 3, 3, 3 },
    graphicsSpellDensity      = { 0, 1, 1, 1, 1, 2, 2, 2, 2, 2 },
    graphicsProjectedTextures = { 0, 0, 1, 1, 1, 1, 1, 1, 1, 1 },
    graphicsViewDistance      = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 },
    graphicsEnvironmentDetail = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 },
    graphicsGroundClutter     = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 },
    groundEffectDensity       = { 16, 24, 32, 48, 64, 96, 128, 160, 208, 256 },
    groundEffectDist          = { 70, 90, 110, 140, 170, 220, 280, 340, 420, 500 },
    terrainLodDist            = { 300, 350, 400, 450, 500, 600, 700, 800, 900, 1000 },
    lodObjectFadeScale        = { 80, 90, 100, 100, 110, 120, 140, 160, 180, 200 },
    lodObjectCullSize         = { 25, 22, 20, 18, 16, 14, 12, 10, 9, 8 },
    doodadLodScale            = { 80, 90, 100, 100, 110, 120, 140, 160, 180, 200 },
    ResampleAlwaysSharpen     = { 0, 0, 1, 1, 1, 1, 1, 1, 1, 1 },
    ffxAntiAliasingMode       = { 1, 1, 2, 2, 4, 4, 4, 4, 4, 4 },
    textureFilteringMode      = { 1, 2, 3, 3, 4, 4, 5, 5, 5, 5 },
}
FT.LADDER = L
FT.MAX_LEVEL = 10

-------------------------------------------------------------------------------
-- Situations
-------------------------------------------------------------------------------
FT.SITUATIONS = {
    { id = "world",      name = "Open World",        offset = 0,  targetFrac = 0.45,
      desc = "Questing and travel. Full draw distance, dense grass and long terrain detail; the scenery is the star here." },
    { id = "city",       name = "Major City",        offset = -1, targetFrac = 0.35,
      desc = "Capitals are crowded with players and props. One step lighter than Open World so busy streets stay smooth." },
    { id = "dungeon",    name = "Dungeon / M+",      offset = 0,  targetFrac = 0.45,
      desc = "Interiors hide the horizon, so detail goes into shadows, lighting and effects while staying responsive for pulls." },
    { id = "raid",       name = "Raid",              offset = -2, targetFrac = 0.35,
      desc = "Twenty-plus players casting at once. Lighter shadows and calmer spell density keep boss mechanics readable and frames steady." },
    { id = "pvp",        name = "PvP / Battleground",offset = -1, targetFrac = 0.50,
      desc = "Responsiveness first: a higher frame target with clear visuals, while keeping the look above the default presets." },
    { id = "screenshot", name = "Screenshot / Max",  offset = 3,  targetFrac = 0.00,
      desc = "Everything at its maximum for screenshots and sightseeing. Never auto-applied." },
}
FT.SIT_BY_ID = {}
for i, s in ipairs(FT.SITUATIONS) do s.index = i; FT.SIT_BY_ID[s.id] = s end

-------------------------------------------------------------------------------
-- Hardware detection (in-game API + optional companion scan file)
-------------------------------------------------------------------------------
-- GPU tier patterns (checked in order). VRAM in GB where the model fixes it.
local GPU_TABLE = {
    { "RTX%s*5090", 5, 32 }, { "RTX%s*5080", 5, 16 }, { "RTX%s*4090", 5, 24 }, { "RTX%s*4080", 5, 16 },
    { "RTX%s*5070%s*Ti", 5, 16 }, { "RX%s*7900", 5, 20 }, { "RX%s*9070%s*XT", 5, 16 },
    { "RTX%s*5070", 4, 12 }, { "RTX%s*4070%s*Ti", 4, 12 }, { "RTX%s*4070", 4, 12 }, { "RTX%s*3090", 4, 24 },
    { "RTX%s*3080%s*Ti", 4, 12 }, { "RTX%s*3080", 4, 10 }, { "RX%s*9070", 4, 16 }, { "RX%s*7800", 4, 16 },
    { "RX%s*69%d0", 4, 16 }, { "RX%s*6800", 4, 16 }, { "RTX%s*2080%s*Ti", 3, 11 },
    { "RTX%s*5060", 3, 8 }, { "RTX%s*4060%s*Ti", 3, 8 }, { "RTX%s*3070", 3, 8 }, { "RTX%s*3060%s*Ti", 3, 8 },
    { "RTX%s*2080", 3, 8 }, { "RX%s*7700", 3, 12 }, { "RX%s*67%d0", 3, 12 }, { "Arc.*B580", 3, 12 }, { "Arc.*A770", 3, 16 },
    { "RTX%s*4060", 2, 8 }, { "RTX%s*3060", 2, 12 }, { "RTX%s*3050", 2, 8 }, { "RTX%s*2070", 2, 8 }, { "RTX%s*2060", 2, 6 },
    { "GTX%s*1080", 2, 8 }, { "GTX%s*1660", 2, 6 }, { "RX%s*7600", 2, 8 }, { "RX%s*66%d0", 2, 8 }, { "RX%s*5700", 2, 8 },
    { "Arc.*A750", 2, 8 }, { "Arc.*A580", 2, 8 },
    { "GTX%s*1070", 1, 8 }, { "GTX%s*1650", 1, 4 }, { "GTX%s*1060", 1, 6 }, { "RX%s*5[5-6]00", 1, 4 },
    { "RX%s*5[78]0", 1, 8 }, { "RX%s*6500", 1, 4 },
    { "Radeon%(TM%)%s*Graphics", 0, nil }, { "Radeon%s+Graphics", 0, nil }, { "Iris", 0, nil }, { "UHD", 0, nil }, { "Arc%(TM%)%s*Graphics", 0, nil },
}
local TIER_LEVEL = { [0] = 3, [1] = 5, [2] = 7, [3] = 8, [4] = 9, [5] = 10 }

function FT.ClassifyGPU(name)
    if type(name) ~= "string" or name == "" then return nil, nil end
    for _, row in ipairs(GPU_TABLE) do
        if name:find(row[1]) then return row[2], row[3] end
    end
    return nil, nil
end

-- Adapter names can carry an index suffix ("NVIDIA GeForce RTX 3080 [2]"); strip it.
function FT.CleanAdapterName(n)
    n = tostring(n or "")
    n = n:gsub("%s*%[%d+%]", ""):gsub("%s*%(%d+%)%s*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return n
end

local VIRTUAL_NAMES = { "[Vv]irtual", "^Meta", "Oculus", "Parsec", "Basic Render", "Basic Display", "Remote", "Mirage",
    "[Ii]ndirect", "spacedesk", "DisplayLink", "Citrix", "Sunshine", "Microsoft" }
function FT.IsVirtualAdapter(name)
    for _, p in ipairs(VIRTUAL_NAMES) do if name:find(p) then return true end end
    return false
end

local function readAdapters()
    local list = {}
    if C_VideoOptions and C_VideoOptions.GetGxAdapterInfo then
        local ok, info = safecall(C_VideoOptions.GetGxAdapterInfo)
        if ok and type(info) == "table" then
            for _, a in ipairs(info) do
                if type(a) == "table" and type(a.name) == "string" then
                    local clean = FT.CleanAdapterName(a.name)
                    local dup = false
                    for _, e in ipairs(list) do if e.name == clean then dup = true end end
                    if clean ~= "" and not dup then
                        list[#list + 1] = { name = clean, lowPower = a.isLowPower and true or false, external = a.isExternal and true or false,
                            virtual = FT.IsVirtualAdapter(clean) }
                    end
                end
            end
        end
    end
    return list
end

local function readScreen()
    local w, h
    if GetPhysicalScreenSize then
        local ok, a, b = safecall(GetPhysicalScreenSize)
        if ok and tonumber(a) and tonumber(b) then w, h = tonumber(a), tonumber(b) end
    end
    if (not w) and C_VideoOptions and C_VideoOptions.GetCurrentGameWindowSize then
        local ok, v = safecall(C_VideoOptions.GetCurrentGameWindowSize)
        if ok and type(v) == "table" and v.x then w, h = v.x, v.y end
    end
    return w, h
end

local function readMonitors()
    local mons = {}
    if GetMonitorCount and GetMonitorName then
        local ok, n = safecall(GetMonitorCount)
        if ok and tonumber(n) then
            for i = 1, math.min(tonumber(n), 8) do
                local ok2, nm = safecall(GetMonitorName, i)
                mons[#mons + 1] = (ok2 and type(nm) == "string") and nm or ("Monitor " .. i)
            end
        end
    end
    return mons
end

-- Build the hardware picture. ext = WFAdaptiveGraphicsExternalScan (written by the optional companion).
function FT.DetectHardware()
    local hw = { source = {} }
    local ext = type(WFAdaptiveGraphicsExternalScan) == "table" and WFAdaptiveGraphicsExternalScan or nil
    hw.adapters = readAdapters()
    -- Prefer a real graphics card: not virtual, known tier first, then not low-power.
    local gpuName, bestScore
    for _, a in ipairs(hw.adapters) do
        local tier = FT.ClassifyGPU(a.name)
        local score = (a.virtual and -100 or 0) + (a.lowPower and -10 or 0) + (tier and (tier * 10 + 5) or 0)
        if not bestScore or score > bestScore then gpuName, bestScore = a.name, score end
    end
    if ext and type(ext.gpu) == "table" and ext.gpu.name then
        local extName = FT.CleanAdapterName(ext.gpu.name)
        local chosenIsReal = gpuName and not FT.IsVirtualAdapter(gpuName)
        if not gpuName or not chosenIsReal or (not FT.ClassifyGPU(gpuName) and FT.ClassifyGPU(extName)) then gpuName = extName end
        hw.vramGB = tonumber(ext.gpu.vramGB)
        hw.driver = ext.gpu.driver
        hw.source.vram = "companion scan"
    end
    hw.gpu = gpuName or "Unknown GPU"
    local tier, vram = FT.ClassifyGPU(hw.gpu)
    hw.tier = tier
    if not hw.vramGB and vram then hw.vramGB = vram; hw.source.vram = "GPU model table" end

    hw.width, hw.height = readScreen()
    hw.monitors = readMonitors()
    if ext and type(ext.monitors) == "table" and ext.monitors[1] then
        local p = ext.monitors[1]
        hw.refresh = tonumber(p.hz)
        hw.source.refresh = "companion scan"
        if not hw.width and p.width then hw.width, hw.height = tonumber(p.width), tonumber(p.height) end
        hw.extMonitors = ext.monitors
    end
    if ext then
        hw.cpu = ext.cpu; hw.ramGB = tonumber(ext.ramGB); hw.hdr = ext.hdr; hw.hags = ext.hags
        hw.gameMode = ext.gameMode; hw.warnings = ext.warnings; hw.scanTime = ext.scanTime
        hw.gpuLog = ext.gpuLog
        if type(ext.lastBackup) == "table" then hw.lastBackup = ext.lastBackup end
    end
    if type(WFAdaptiveGraphicsGpuLog) == "table" then hw.gpuLog = WFAdaptiveGraphicsGpuLog end
    return hw
end

-------------------------------------------------------------------------------
-- Profile generation
-------------------------------------------------------------------------------
-- settings: { refresh = number, levelBias = number }, db = saved variables (for user offsets)
function FT.FrameCap(refresh)
    refresh = tonumber(refresh) or 60
    return clamp(round(refresh) - 3, 30, 240)
end

function FT.TargetFPS(sit, cap)
    if sit.targetFrac <= 0 then return 30 end
    local t = math.floor(cap * sit.targetFrac)
    local floorT = math.min(cap, 60)
    if t < floorT then t = floorT end
    return t
end

function FT.BaseLevel(hw, originalQuality)
    local level
    if hw.tier ~= nil then
        level = TIER_LEVEL[hw.tier] or 7
    else
        local q = tonumber(originalQuality)
        level = q and clamp(q + 1, 3, 9) or 7
    end
    local mp = (hw.width and hw.height) and (hw.width * hw.height / 1e6) or nil
    if mp then
        if mp > 12 then level = level - 2
        elseif mp > 7.5 then level = level - 1
        elseif mp < 2.2 then level = level + 1 end
    end
    if hw.vramGB and hw.vramGB <= 4 then level = level - 1 end
    return clamp(level, 1, FT.MAX_LEVEL)
end

function FT.LevelValues(level, hw, sitId)
    level = clamp(level, 1, FT.MAX_LEVEL)
    local v = {}
    for key, arr in pairs(L) do v[key] = arr[level] end
    v.groundEffectFade = round(v.groundEffectDist * 0.74)
    -- VRAM guards
    local vram = hw and hw.vramGB
    if vram then
        if vram < 3 then v.graphicsTextureResolution = 0
        elseif vram <= 4 then v.graphicsTextureResolution = math.min(v.graphicsTextureResolution, 1) end
        if vram <= 6 then
            v.groundEffectDensity = math.min(v.groundEffectDensity, 160)
            v.graphicsShadowQuality = math.min(v.graphicsShadowQuality, 4)
        end
    end
    -- Situation flavour
    if sitId == "raid" then
        v.graphicsSpellDensity = math.min(v.graphicsSpellDensity, 1)
    elseif sitId == "city" then
        v.groundEffectDensity = round(v.groundEffectDensity * 0.75)
    end
    v.RenderScale = 1
    v.useTargetFPS = 0
    v.useMaxFPS = 1
    v.vsync = 0      -- the frame cap does the pacing; vsync only adds input lag
    return v
end

-- Returns profiles[sitId] = { level, cap, target, values, desc }
function FT.GenerateProfiles(hw, settings, db)
    local profiles = {}
    local cap = FT.FrameCap(settings and settings.refresh)
    local base = FT.BaseLevel(hw, settings and settings.originalQuality)
    local offsets = (db and db.levelOffsets) or {}
    local custom = (db and db.custom) or {}
    for _, sit in ipairs(FT.SITUATIONS) do
        local level = clamp(base + sit.offset + (offsets[sit.id] or 0), 1, FT.MAX_LEVEL)
        if sit.id == "screenshot" then level = FT.MAX_LEVEL end
        local values = FT.LevelValues(level, hw, sit.id)
        values.maxFPS = cap
        if type(custom[sit.id]) == "table" then
            for k, val in pairs(custom[sit.id]) do
                if FT.CVAR_BY_KEY[k] and k ~= "RenderScale" then values[k] = val end
            end
        end
        profiles[sit.id] = { id = sit.id, name = sit.name, level = level, cap = cap,
            target = FT.TargetFPS(sit, cap), values = values, desc = sit.desc }
    end
    return profiles, base, cap
end

-------------------------------------------------------------------------------
-- Comparison helpers
-------------------------------------------------------------------------------
function FT.Same(a, b)
    if a == nil or b == nil then return a == b end
    local na, nb = tonumber(a), tonumber(b)
    if na and nb then return math.abs(na - nb) < 0.0005 end
    return tostring(a) == tostring(b)
end

function FT.ReadManaged()
    local cur = {}
    for _, c in ipairs(FT.CVARS) do cur[c.key] = FT.GetCVar(c.key) end
    return cur
end

-- What the live game should look like right now for a situation: its profile, with the active
-- Adaptive step and any values the client insisted on layered on top. Compare, Overview and the
-- drift warning all use this one reference.
function FT.ExpectedValues(id)
    local db = FT.db
    id = id or (db and db.activeSituation)
    local p = id and FT.profiles and FT.profiles[id]
    if not p then return nil end
    local v = {}
    for k, x in pairs(p.values) do v[k] = x end
    if db and id == db.activeSituation then
        local st = FT.adapt
        if st and st.sit == id and (st.depth or 0) > 0 and FT.AdaptValues then
            for k, x in pairs(FT.AdaptValues(p, st.depth, FT.hw)) do v[k] = x end
        end
        local adj = db.lastApply and db.lastApply.sit == id and db.lastApply.adjusted
        if type(adj) == "table" then for k, x in pairs(adj) do v[k] = x end end
    end
    return v, p
end

-- Rows for the Compare tab: { key, label, live, profile, expected, original, drift }
-- drift = live differs from what is expected (the active situation) or from the profile (any other).
function FT.Diff(profile, original, expected)
    local rows = {}
    for _, c in ipairs(FT.CVARS) do
        local live = FT.GetCVar(c.key)
        local want = profile and profile.values and profile.values[c.key]
        local exp = expected and expected[c.key]
        if exp == nil then exp = want end
        local orig = original and original[c.key]
        rows[#rows + 1] = { key = c.key, label = c.label, live = live, profile = want, expected = exp, original = orig,
            drift = (exp ~= nil and live ~= nil and not FT.Same(live, exp)) }
    end
    return rows
end

-------------------------------------------------------------------------------
-- Situation detection
-------------------------------------------------------------------------------
local CAPITAL_MAPS = { [84]=true,[85]=true,[86]=true,[87]=true,[88]=true,[89]=true,[90]=true,[103]=true,[110]=true,
    [1453]=true,[1454]=true,[1455]=true,[1456]=true,[1457]=true,[1458]=true,[1947]=true,[1954]=true }
local CAPITAL_NAMES = { ["Stormwind City"]=true, ["Orgrimmar"]=true, ["Ironforge"]=true, ["Undercity"]=true,
    ["Thunder Bluff"]=true, ["Darnassus"]=true, ["The Exodar"]=true, ["Silvermoon City"]=true, ["Shattrath City"]=true, ["Dalaran"]=true }

function FT.DetectSituation()
    if IsInInstance then
        local ok, inInst, instType = safecall(IsInInstance)
        if ok and inInst then
            if instType == "raid" then return "raid" end
            if instType == "party" or instType == "scenario" then return "dungeon" end
            if instType == "pvp" or instType == "arena" then return "pvp" end
        end
    end
    local mapID
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, id = safecall(C_Map.GetBestMapForUnit, "player")
        if ok then mapID = id end
    end
    if mapID and CAPITAL_MAPS[mapID] then return "city" end
    if GetRealZoneText then
        local ok, zone = safecall(GetRealZoneText)
        if ok and zone and CAPITAL_NAMES[zone] then return "city" end
    end
    return "world"
end

-------------------------------------------------------------------------------
-- Apply / verify
-------------------------------------------------------------------------------
-- Applies values in two phases (preset first, then individual settings) and
-- reads every value back. callback(result) gets { applied, adjusted = {key={req,got}}, failed }.
function FT.ApplyValues(values, label, callback)
    if InCombatLockdown and InCombatLockdown() then
        if callback then callback({ blocked = "combat" }) end
        return false
    end
    local result = { applied = 0, adjusted = {}, failed = {}, retried = {}, label = label }
    local function mismatches()
        local bad = {}
        for _, c in ipairs(FT.CVARS) do
            local v = values[c.key]
            if v ~= nil then
                local got = FT.GetCVar(c.key)
                if got ~= nil and not FT.Same(got, v) then bad[#bad + 1] = c.key end
            end
        end
        return bad
    end
    -- 1. the preset first (the client may rewrite many individual settings when it changes)
    if values.graphicsQuality ~= nil then
        if FT.SetCVar("graphicsQuality", values.graphicsQuality) then result.applied = result.applied + 1
        else result.failed[#result.failed + 1] = "graphicsQuality" end
    end
    -- 2. the individual settings, after the preset has settled
    After(0.5, function()
        for _, c in ipairs(FT.CVARS) do
            local v = values[c.key]
            if c.key ~= "graphicsQuality" and v ~= nil then
                if FT.SetCVar(c.key, v) then result.applied = result.applied + 1
                else result.failed[#result.failed + 1] = c.key end
            end
        end
        -- 3. verify; anything the client changed behind our back gets written once more
        After(1.0, function()
            for _, k in ipairs(mismatches()) do
                result.retried[k] = true
                FT.SetCVar(k, values[k])
            end
            -- 4. final verify; what is still different is the client's own choice
            After(1.0, function()
                for _, k in ipairs(mismatches()) do
                    result.adjusted[k] = { req = tostring(values[k]), got = tostring(FT.GetCVar(k)), retried = result.retried[k] and true or false }
                end
                if callback then callback(result) end
            end)
        end)
    end)
    return true
end

function FT.RaidSlotValues(values)
    local out = {}
    for base, raidKey in pairs(FT.RAID_SLOT) do
        local v = values[base]
        if v ~= nil then
            if raidKey == "raidGraphicsSpellDensity" then v = math.min(tonumber(v) or 1, 1) end
            out[raidKey] = v
        end
    end
    return out
end

-------------------------------------------------------------------------------
-- Benchmark statistics
-------------------------------------------------------------------------------
-- frameTimes: array of seconds per frame. Returns avg FPS, 1% low FPS, median ms, p99 ms, spread ms.
function FT.BenchStats(frameTimes)
    local n = #frameTimes
    if n < 10 then return nil end
    local total = 0
    local sorted = {}
    for i = 1, n do total = total + frameTimes[i]; sorted[i] = frameTimes[i] end
    table.sort(sorted)
    local function pct(p) local idx = clamp(math.ceil(n * p), 1, n); return sorted[idx] end
    local p50, p99 = pct(0.50), pct(0.99)
    -- 1% low: average FPS over the slowest 1% of frames
    local worstCount = math.max(1, math.floor(n * 0.01))
    local worstTotal = 0
    for i = n - worstCount + 1, n do worstTotal = worstTotal + sorted[i] end
    return {
        frames = n, seconds = total,
        avg = n / total,
        low1 = worstCount / worstTotal,
        p50ms = p50 * 1000, p99ms = p99 * 1000,
        spreadms = (p99 - p50) * 1000,
    }
end

-- Suggest a step: +1 when comfortably above target, -1 when below.
function FT.Suggest(stats, profile)
    if not stats or not profile then return 0, "No data." end
    local target = profile.target
    if profile.id == "screenshot" then return 0, "Screenshot / Max is not tuned by benchmark." end
    if stats.avg < target or stats.low1 < target * 0.6 then
        if profile.level > 1 then return -1, string.format("Average %.0f FPS (1%% low %.0f) is below the %d FPS target. Step down one level.", stats.avg, stats.low1, target) end
        return 0, "Already at the lightest level."
    end
    if stats.avg >= target * 1.3 and stats.low1 >= target then
        if profile.level < FT.MAX_LEVEL then return 1, string.format("Average %.0f FPS (1%% low %.0f) is well above the %d FPS target. Step up one level for better visuals.", stats.avg, stats.low1, target) end
        return 0, "Already at the maximum level."
    end
    return 0, string.format("Average %.0f FPS (1%% low %.0f) holds the %d FPS target. Keep this level.", stats.avg, stats.low1, target)
end

-------------------------------------------------------------------------------
-- Saved variables
-------------------------------------------------------------------------------
function FT.InitDB()
    -- One-time copy of settings saved by the old WoW Forever Adaptive Graphics addon.
    local legacy = rawget(_G, "WFAdaptiveGraphicsDB")
    if type(WildFPSDB) ~= "table" and type(legacy) == "table" then WildFPSDB = legacy end
    WildFPSDB = type(WildFPSDB) == "table" and WildFPSDB or {}
    local db = WildFPSDB
    db.version = FT.VERSION
    db.levelOffsets = db.levelOffsets or {}
    db.custom = db.custom or {}
    db.benchRuns = db.benchRuns or {}
    db.snapshots = db.snapshots or {}
    db.adjusted = db.adjusted or {}
    db.minimap = db.minimap or { angle = 215, hide = false }
    db.fpsMinimap = db.fpsMinimap or {}
    if db.autoSwitch == nil then db.autoSwitch = true end    -- fully automatic by default (toggle in Overview)
    if db.notify == nil then db.notify = true end
    if db.adaptive == nil then db.adaptive = true end
    db.log = db.log or {}
    db.cpuLimited = db.cpuLimited or {}
    if db.logTab == nil then db.logTab = true end
    if db.chatLevel ~= "off" and db.chatLevel ~= "summary" and db.chatLevel ~= "verbose" then db.chatLevel = "summary" end        -- Adaptive mode on by default (toggle in Overview)
    FT.db = db
    return db
end

-- Capture the player's graphics settings before WildFPS ever changes them.
function FT.CaptureOriginal()
    local db = FT.db
    if db.original then
        -- Settings this addon did not manage in an earlier version were never written by it, so their live
        -- value is still the player's own: record it so Restore can cover them too.
        local added = false
        for _, c in ipairs(FT.CVARS) do
            if db.original[c.key] == nil then
                local live = FT.GetCVar(c.key)
                local touched = db.lastApply and type(db.lastApply.readback) == "table" and db.lastApply.readback[c.key] ~= nil
                if live ~= nil and not touched then db.original[c.key] = live; added = true end
            end
        end
        return added
    end
    local snap = {}
    for _, c in ipairs(FT.CVARS) do snap[c.key] = FT.GetCVar(c.key) end
    for _, rk in pairs(FT.RAID_SLOT) do snap[rk] = FT.GetCVar(rk) end
    db.original = snap
    db.originalTime = time and time() or 0
    db.originalBuild = FT.BuildString()
    return true
end

function FT.BuildString()
    if GetBuildInfo then
        local ok, version, build = safecall(GetBuildInfo)
        if ok and version then return tostring(version) .. "." .. tostring(build) end
    end
    return "unknown"
end

function FT.TakeSnapshot(name)
    local snap = { name = name or ("Snapshot " .. (#FT.db.snapshots + 1)), time = time and time() or 0, values = {} }
    for _, c in ipairs(FT.CVARS) do snap.values[c.key] = FT.GetCVar(c.key) end
    table.insert(FT.db.snapshots, 1, snap)
    while #FT.db.snapshots > 5 do table.remove(FT.db.snapshots) end
    return snap
end

-- Drift: live values versus what is expected for the active situation (see ExpectedValues).
function FT.CheckDrift()
    local db = FT.db
    local last = db.lastApply
    if type(last) ~= "table" or not db.activeSituation then return nil end
    local exp = FT.ExpectedValues(db.activeSituation)
    if not exp then return nil end
    local drift = {}
    for _, c in ipairs(FT.CVARS) do
        local want = exp[c.key]
        if want ~= nil then
            local live = FT.GetCVar(c.key)
            if live ~= nil and not FT.Same(live, want) then drift[#drift + 1] = { key = c.key, was = want, now = live } end
        end
    end
    table.sort(drift, function(a, b) return a.key < b.key end)
    local buildChanged = last.build and last.build ~= FT.BuildString()
    return drift, buildChanged, last
end


-------------------------------------------------------------------------------
-- Logging (panel log, "Adaptive" chat tab, chat notice levels)
-------------------------------------------------------------------------------
do
-- WildFPS - logging
-- FT.Log(msg, kind): kind "user" (answer to something the player did), "summary" (one concise line)
-- or "detail" (everything else). Every line goes to the panel log (kept in SavedVariables) and,
-- when enabled, to a dedicated "Adaptive" chat tab. The main chat only gets what the Chat notices
-- level allows: Off = only direct answers, Summary = + one line per zone change, Verbose = everything.


local LOG_CAP = 200
local TAB_NAME = "Adaptive"

local function strip(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function clock() if GetTime then return GetTime() end return time and time() or 0 end

local function windowCount() return tonumber(NUM_CHAT_WINDOWS) or 10 end

-- Find our chat tab by name (never touches other windows).
function FT.FindLogFrame()
    if not GetChatWindowInfo then return nil end
    for i = 1, windowCount() do
        local ok, name, _, _, _, _, _, shown, _, docked = pcall(GetChatWindowInfo, i)
        if ok and name == TAB_NAME then
            local f = _G["ChatFrame" .. i]
            if f and f.AddMessage and (shown or docked or f.isDocked == true) then return f, i end
        end
    end
    return nil
end

local function hasFreeWindow()
    if not GetChatWindowInfo then return false end
    for i = 1, windowCount() do
        local ok, name, _, _, _, _, _, shown, _, docked = pcall(GetChatWindowInfo, i)
        local f = _G["ChatFrame" .. i]
        if ok and f and not shown and not docked and f.isDocked ~= true then return true end
    end
    return false
end

-- Only addon output should appear on the new tab.
local function prune(f)
    if ChatFrame_RemoveAllMessageGroups then pcall(ChatFrame_RemoveAllMessageGroups, f)
    elseif ChatFrame_RemoveMessageGroup and type(f.messageTypeList) == "table" then
        local list = {}
        for i, g in ipairs(f.messageTypeList) do list[i] = g end
        for _, g in ipairs(list) do pcall(ChatFrame_RemoveMessageGroup, f, g) end
    end
    if ChatFrame_RemoveAllChannels then pcall(ChatFrame_RemoveAllChannels, f)
    elseif ChatFrame_RemoveChannel and type(f.channelList) == "table" then
        local list = {}
        for i, c in ipairs(f.channelList) do list[i] = c end
        for _, c in ipairs(list) do pcall(ChatFrame_RemoveChannel, f, c) end
    end
end

-- Chat window layout is saved per character, so the "Adaptive" tab has to be checked for each
-- character. Preferences are keyed by character inside the account-wide DB (no new SavedVariables).
function FT.CharKey()
    local name = UnitName and UnitName("player")
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
    if not name or name == "" or name == UNKNOWNOBJECT then return nil end
    return tostring(name) .. "-" .. tostring(realm):gsub("%s+", "")
end

local function charPref(create)
    local db = FT.db
    local key = FT.CharKey()
    if not db or not key then return nil end
    db.logTabChars = db.logTabChars or {}
    if not db.logTabChars[key] and create then db.logTabChars[key] = {} end
    return db.logTabChars[key], key
end
FT.LogTabCharPref = charPref

-- true when this character turned the tab off or closed it on purpose
function FT.LogTabDisabledForChar()
    local p = charPref(false)
    return p ~= nil and p.disabled == true
end

function FT.SetLogTabDisabledForChar(off)
    local p = charPref(true)
    if p then p.disabled = off and true or nil end
end

-- Find or (once) create the tab. Returns the chat frame or nil; FT.logTabState explains why not.
function FT.EnsureLogTab(create, force)
    local db = FT.db
    if not db or not db.logTab then FT.logFrame = nil; FT.logTabState = "off"; return nil end
    local f = FT.FindLogFrame()
    if f then
        FT.logFrame = f; FT.logTabState = "ready"
        local p = charPref(true); if p then p.seen = true end
        return f
    end
    FT.logFrame = nil
    if FT.LogTabDisabledForChar() and not force then FT.logTabState = "disabled"; return nil end
    if not create then
        if FT.logTabState == nil or FT.logTabState == "ready" or FT.logTabState == "off" or FT.logTabState == "disabled" then
            local p = charPref(false)
            FT.logTabState = (p and p.seen) and "missing" or "none"
        end
        return nil
    end
    if InCombatLockdown and InCombatLockdown() then FT.logTabState = "waiting"; return nil end
    if not FCF_OpenNewWindow then FT.logTabState = "unavailable"; return nil end
    if not hasFreeWindow() then FT.logTabState = "nofree"; return nil end
    local prev = SELECTED_DOCK_FRAME
    local ok, frame = pcall(FCF_OpenNewWindow, TAB_NAME, true)
    if not ok or type(frame) ~= "table" then frame = FT.FindLogFrame() end
    if type(frame) ~= "table" or not frame.AddMessage then FT.logTabState = "unavailable"; return nil end
    prune(frame)
    if FCF_SelectDockFrame then pcall(FCF_SelectDockFrame, prev or DEFAULT_CHAT_FRAME) end
    FT.logFrame = frame
    db.logTabCreated = true
    local p = charPref(true); if p then p.seen = true end
    FT.logTabState = "ready"
    pcall(frame.AddMessage, frame, FT.PREFIX .. ": log tab ready. Detailed activity (profile changes, Adaptive steps, benchmarks) is written here.")
    return frame
end

-- Once per session (and again if the first try had to wait for combat or a free window):
-- look for this character's "Adaptive" tab by name; create it if missing, unless this character
-- closed or disabled it, or had it before and it is gone now (= closed on purpose).
function FT.LogTabSessionCheck(attempt)
    local db = FT.db
    attempt = attempt or 1
    if not db or not db.logTab then FT.logTabState = "off"; return end
    if FT.logTabChecked then return end
    local f = FT.FindLogFrame()
    if f then
        FT.logTabChecked = true
        FT.logFrame = f; FT.logTabState = "ready"
        local p = charPref(true); if p then p.seen = true end
        return
    end
    if FT.LogTabDisabledForChar() then FT.logTabChecked = true; FT.logFrame = nil; FT.logTabState = "disabled"; return end
    local p = charPref(false)
    if p and p.seen then
        -- this character had the tab before and it is gone: treat that as closed on purpose
        FT.SetLogTabDisabledForChar(true)
        FT.logTabChecked = true; FT.logFrame = nil; FT.logTabState = "disabled"
        return
    end
    if InCombatLockdown and InCombatLockdown() then FT.logTabState = "waiting"; FT.logTabRetry = true; return end
    FT.EnsureLogTab(true)
    if FT.logTabState == "ready" then FT.logTabChecked = true
    elseif FT.logTabState == "nofree" and attempt < 3 then
        FT.After(5, function() FT.LogTabSessionCheck(attempt + 1) end)
    else
        FT.logTabChecked = true
    end
end

function FT.RecreateLogTab()
    local db = FT.db
    db.logTab = true
    FT.SetLogTabDisabledForChar(false)
    FT.logTabChecked = true
    local f = FT.EnsureLogTab(true)
    if f then
        FT.Log("Log tab ready.", "user")
    else
        local why = ({ nofree = "no free chat window is available (close one, or the game's chat window limit is reached)",
            unavailable = "this client does not allow it", waiting = "you are in combat; try again afterwards" })[FT.logTabState or ""] or "it could not be created"
        FT.Log("Could not create the Adaptive chat tab: " .. why .. ". Details stay in the panel (Log tab).", "user")
    end
    if FT.UI and FT.UI.Refresh then FT.UI.Refresh() end
end

function FT.LogTabStatus()
    local db = FT.db
    if not db.logTab then return "Chat log tab: off" end
    local s = FT.logTabState
    if s == "ready" then return "Chat log tab: ready (\"" .. TAB_NAME .. "\")" end
    if s == "missing" then return "Chat log tab: closed. Use Recreate log tab to bring it back." end
    if s == "disabled" then return "Chat log tab: closed or turned off on this character. Use Recreate log tab to bring it back." end
    if s == "nofree" then return "Chat log tab: no free chat window, using the panel log only" end
    if s == "unavailable" then return "Chat log tab: not available on this client, using the panel log only" end
    if s == "waiting" then return "Chat log tab: will be created after combat" end
    return "Chat log tab: not created yet"
end

local lastMsg, lastKind, lastAt = nil, nil, -100
local lastFind = -100
local noticed = false

function FT.Log(msg, kind)
    kind = kind or "detail"
    msg = tostring(msg)
    local db = FT.db
    local plain = strip(msg)
    local t = clock()
    if plain == lastMsg and kind == lastKind and math.abs(t - lastAt) < 1 then return end   -- identical line within 1 s: drop
    lastMsg, lastKind, lastAt = plain, kind, t

    if db then
        db.log = db.log or {}
        db.log[#db.log + 1] = { t = time and time() or 0, m = plain }
        while #db.log > LOG_CAP do table.remove(db.log, 1) end
    end

    local stamp = date and (date("%H:%M:%S") .. " ") or ""
    local tabFrame
    if db and db.logTab then
        if not FT.logFrame and t - lastFind > 20 then lastFind = t; FT.EnsureLogTab(false) end
        tabFrame = FT.logFrame
        if tabFrame == DEFAULT_CHAT_FRAME then tabFrame = nil end
        if tabFrame then pcall(tabFrame.AddMessage, tabFrame, "|cffa0a0a0" .. stamp .. "|r" .. msg) end
    end

    local level = (db and db.chatLevel) or "summary"
    local show = (kind == "user") or (kind == "summary" and level ~= "off") or (level == "verbose")
    if show then
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
            DEFAULT_CHAT_FRAME:AddMessage(FT.PREFIX .. ": " .. msg)
        elseif print then
            print("WildFPS: " .. plain)
        end
    elseif db and db.logTab and not tabFrame and not noticed and (FT.logTabState == "nofree" or FT.logTabState == "unavailable") then
        noticed = true
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
            DEFAULT_CHAT_FRAME:AddMessage(FT.PREFIX .. ": the Adaptive chat tab could not be created; detailed activity is in the panel (/adaptive > Log).")
        end
    end
    if FT.UI and FT.UI.RefreshLog and FT.UI.current == 8 then FT.UI.RefreshLog() end
end

-- One line per zone change: adaptive activity since the last one (+ an optional profile-switch part).
function FT.FlushSummary(extra)
    local parts = {}
    local carried = FT.pendingAdaptSummary
    FT.pendingAdaptSummary = nil
    if extra then parts[#parts + 1] = extra end
    local a = FT.AdaptSummaryText and FT.AdaptSummaryText()
    if carried then parts[#parts + 1] = carried end
    if a then parts[#parts + 1] = a end
    if #parts > 0 then FT.Log(table.concat(parts, "  |  "), "summary") end
end
end

return FT
