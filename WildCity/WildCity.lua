-- WildCity: in a capital, lower the settings that load WoW's main thread (view distance, environment
-- detail, ground clutter, particles, draw distance) and pause Spy; on leaving, put back exactly what
-- the player had. The player's values are kept in SavedVariables, so a /reload or logout inside a
-- city still restores them.
-- WildCity is an edited copy of CityMode 1.0.0 by zeroge / diegodiaz1256 (MIT).

local ADDON, ns = ...
local es = GetLocale() == "esES" or GetLocale() == "esMX"
ns.L = function(en, sp) return es and sp or en end
local L = ns.L
local PREFIX = "|cff66ccffWildCity|r: "

-- WoW Forever uiMapIDs of the six capitals
ns.CAPITALS = {
    { id = 1453, name = L("Stormwind", "Ventormenta") },
    { id = 1455, name = L("Ironforge", "Forjaz") },
    { id = 1457, name = L("Darnassus", "Darnassus") },
    { id = 1454, name = L("Orgrimmar", "Orgrimmar") },
    { id = 1456, name = L("Thunder Bluff", "Cima del Trueno") },
    { id = 1458, name = L("Undercity", "Entrañas") },
}

-- CVars changed in city mode, in apply order: graphics presets rewrite their underlying CVars,
-- so the explicit farclip goes last.
ns.CVARS = { "graphicsViewDistance", "graphicsEnvironmentDetail", "graphicsGroundClutter", "graphicsParticleDensity", "farclip" }

local DEFAULTS = {
    enabled = true,
    pauseSpy = true,
    chat = true,
    city = { graphicsViewDistance = 3, graphicsEnvironmentDetail = 3, graphicsGroundClutter = 2, graphicsParticleDensity = 2, farclip = 3000 },
    capitals = { [1453] = true, [1455] = true, [1457] = true, [1454] = true, [1456] = true, [1458] = true },
}

-- Copy settings that are missing in dest from src (one nested table level: city, capitals).
local function mergeMissing(dest, src)
    if type(src) ~= "table" then return end
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dest[k]) ~= "table" then dest[k] = {} end
            for kk, vv in pairs(v) do
                if dest[k][kk] == nil then dest[k][kk] = vv end
            end
        elseif dest[k] == nil then
            dest[k] = v
        end
    end
end

function ns.db()
    WildCityDB = WildCityDB or {}
    local d = WildCityDB
    -- one-time carry over of settings from CityMode or the old ModoCiudad addon
    if CityModeDB then
        mergeMissing(d, CityModeDB)
        CityModeDB = nil
    end
    if ModoCiudadDB then
        if ModoCiudadDB.saved and not d.saved then d.saved = ModoCiudadDB.saved end
        if ModoCiudadDB.spyPaused and not d.spyPaused then d.spyPaused = ModoCiudadDB.spyPaused end
        ModoCiudadDB = nil
    end
    for k, v in pairs(DEFAULTS) do
        if d[k] == nil then
            if type(v) == "table" then d[k] = {}; for kk, vv in pairs(v) do d[k][kk] = vv end else d[k] = v end
        elseif type(v) == "table" then
            for kk, vv in pairs(v) do if d[k][kk] == nil then d[k][kk] = vv end end
        end
    end
    return d
end

local function say(msg) if ns.db().chat then print(PREFIX .. msg) end end

local function inCapital()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    return map and ns.db().capitals[map] or false
end

local function spyLoaded() return Spy and Spy.EnableSpy and Spy.db and Spy.db.profile end

local function apply()
    local d = ns.db()
    if not d.saved then
        d.saved = {}
        for _, cvar in ipairs(ns.CVARS) do d.saved[cvar] = GetCVar(cvar) end
    end
    for _, cvar in ipairs(ns.CVARS) do SetCVar(cvar, tostring(d.city[cvar])) end
    if d.pauseSpy and not d.spyPaused and spyLoaded() and Spy.db.profile.Enabled then
        Spy:EnableSpy(false, false, true)
        d.spyPaused = true
    elseif not d.pauseSpy and d.spyPaused then
        if spyLoaded() then Spy:EnableSpy(true, false, true) end
        d.spyPaused = nil
    end
end

local function restore()
    local d = ns.db()
    if d.saved then
        for _, cvar in ipairs(ns.CVARS) do
            local v = d.saved[cvar]
            if v then SetCVar(cvar, v) end
        end
        d.saved = nil
    end
    if d.spyPaused then
        if spyLoaded() then Spy:EnableSpy(true, false, true) end
        d.spyPaused = nil
    end
end

ns.active = false
local pending = false
-- force: re-apply city values even if already in city mode (used by the options panel)
function ns.update(force)
    if InCombatLockdown() then pending = true; return end -- graphics/Spy changes wait for combat to end
    pending = false
    local d = ns.db()
    local want = d.enabled and inCapital()
    if want and (force or not ns.active) then
        local was = ns.active
        apply(); ns.active = true
        if not was then say(L("capital: city graphics", "capital: gráficos de ciudad") .. (d.spyPaused and L(", Spy paused.", " y Spy en pausa.") or ".")) end
    elseif not want and (ns.active or d.saved or d.spyPaused) then
        restore(); ns.active = false
        say(L("left the capital: your usual settings.", "fuera de la capital: tus ajustes de siempre."))
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("ZONE_CHANGED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" and not pending then return end
    -- map data can lag a moment after loading screens
    C_Timer.After(event == "PLAYER_ENTERING_WORLD" and 2 or 0.2, function() ns.update() end)
end)

SLASH_WILDCITY1 = "/wildcity"
SLASH_WILDCITY2 = "/wc"
-- old CityMode commands still work after the rename
SLASH_WILDCITY3 = "/citymode"
SLASH_WILDCITY4 = "/cm"
SlashCmdList.WILDCITY = function(msg)
    local d = ns.db()
    msg = strtrim(msg or ""):lower()
    if msg == "toggle" or msg == "on" or msg == "off" then
        if msg == "toggle" then d.enabled = not d.enabled else d.enabled = (msg == "on") end
        print(PREFIX .. (d.enabled and L("enabled.", "activado.") or L("disabled.", "desactivado.")))
        if ns.panelRefresh then ns.panelRefresh() end
        ns.update()
    elseif msg == "status" or msg == "estado" then
        print(PREFIX .. (d.enabled and L("enabled", "activado") or L("disabled", "desactivado")) .. ", " ..
            (ns.active and L("city mode now.", "ahora en modo ciudad.") or L("normal settings now.", "ahora con tus ajustes normales.")))
    else
        ns.openOptions()
    end
end
