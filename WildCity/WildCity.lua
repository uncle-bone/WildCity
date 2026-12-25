-- WildCity: in a capital (or any zone you add, or in manual low mode), lower the settings that
-- load WoW's main thread and pause Spy; on leaving, put back exactly what the player had. The
-- player's values are kept in SavedVariables, so a /reload or logout inside a city still
-- restores them.
-- WildCity is an edited copy of CityMode 1.0.0 by zeroge / diegodiaz1256 (MIT).

local ADDON, ns = ...
local es = GetLocale() == "esES" or GetLocale() == "esMX"
ns.L = function(en, sp) return es and sp or en end
local L = ns.L
local PREFIX = "|cff66ccffWildCity|r: "

-- WoW Forever uiMapIDs of the six capitals. aliases let zone-name matching work if the map
-- lookup returns nothing or an unknown ID.
local function capital(id, en, sp, aliases)
    return { id = id, name = L(en, sp), aliases = aliases }
end

ns.CAPITALS = {
    capital(1453, "Stormwind", "Ventormenta", { "stormwind", "stormwind city", "ventormenta", "ciudad de ventormenta" }),
    capital(1455, "Ironforge", "Forjaz", { "ironforge", "forjaz", "ciudad de forjaz" }),
    capital(1457, "Darnassus", "Darnassus", { "darnassus" }),
    capital(1454, "Orgrimmar", "Orgrimmar", { "orgrimmar" }),
    capital(1456, "Thunder Bluff", "Cima del Trueno", { "thunder bluff", "cima del trueno" }),
    capital(1458, "Undercity", "Entrañas", { "undercity", "entrañas", "ciudad de entrañas" }),
}

-- CVars changed in the presets, in apply order. farclip goes last: graphics presets rewrite
-- their underlying CVars.
ns.CVARS = { "graphicsViewDistance", "graphicsEnvironmentDetail", "graphicsGroundClutter", "graphicsParticleDensity", "farclip" }

-- CVar names the game may use for friendly player and friendly NPC nameplates. "Hide friendly
-- nameplates" hides every one the client has, so player and NPC names both go away.
ns.NAMEPLATE_CVARS = {
    "nameplateShowFriendlyPlayers", "nameplateShowFriends",
    "nameplateShowFriendlyNPCs", "nameplateShowFriendlyNpcs",
}

-- Optional extra CVars. Each is off by default and only changes in city/low mode.
ns.EXTRA_DEFS = {
    { flag = "nameplates", cvar = "nameplateShowFriendlyPlayers", cvars = ns.NAMEPLATE_CVARS, label = L("Hide friendly nameplates", "Ocultar nombreplatos de aliados") },
    { flag = "shadows", cvar = "graphicsShadowQuality", label = L("Lower shadows", "Bajar sombras") },
    { flag = "spellEffects", cvar = "graphicsSpellDensity", label = L("Lower spell effects", "Bajar efectos de hechizos") },
}

local function defCvars(def)
    return def.cvars or { def.cvar }
end

-- CVars that the game's graphics preset sliders rewrite as a side effect (Ground Clutter,
-- Particle Density, View Distance, Environment Detail). WildCity saves and restores them too,
-- so custom grass, weather and object settings (for example from ForeverVisuals) survive a
-- city visit.
local SIDE_EFFECT_CVARS = {
    "groundEffectDensity", "groundEffectDist", "groundEffectFade",
    "weatherDensity", "lodObjectCullSize", "lodObjectFadeScale",
}
ns.SIDE_EFFECT_CVARS = SIDE_EFFECT_CVARS

local DEFAULTS = {
    enabled = true,
    pauseSpy = true,
    chat = true,
    lowMode = false,
    city = {
        graphicsViewDistance = 3,
        graphicsEnvironmentDetail = 3,
        graphicsGroundClutter = 2,
        graphicsParticleDensity = 2,
        farclip = 3000,
        nameplateShowFriendlyPlayers = 0,
        nameplateShowFriends = 0,
        nameplateShowFriendlyNPCs = 0,
        nameplateShowFriendlyNpcs = 0,
        graphicsShadowQuality = 0,
        graphicsSpellDensity = 0,
    },
    capitals = { [1453] = true, [1455] = true, [1457] = true, [1454] = true, [1456] = true, [1458] = true },
    extras = { nameplates = false, shadows = false, spellEffects = false },
    extraZones = {},
    -- Adaptive Graphics settings (WildCityDB.adaptive). Off by default: capital mode stays in charge.
    adaptive = {},
}

-- Copy settings that are missing in dest from src (one nested table level: city, capitals, extras).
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

local function copyValues(src)
    if type(src) ~= "table" then return nil end
    local out = {}
    for k, v in pairs(src) do out[k] = v end
    return out
end

function ns.db()
    WildCityDB = WildCityDB or {}
    local d = WildCityDB
    -- Copy settings once from CityMode or the old ModoCiudad addon. The old databases are kept
    -- intact so a rollback works and a separate CityMode install keeps its settings.
    if not d.migrated then
        if type(CityModeDB) == "table" then mergeMissing(d, CityModeDB) end
        if type(ModoCiudadDB) == "table" then
            if ModoCiudadDB.saved and not d.saved then d.saved = copyValues(ModoCiudadDB.saved) end
            if ModoCiudadDB.spyPaused and not d.spyPaused then d.spyPaused = ModoCiudadDB.spyPaused end
        end
        d.migrated = true
    end
    for k, v in pairs(DEFAULTS) do
        if d[k] == nil then
            if type(v) == "table" then
                d[k] = {}
                for kk, vv in pairs(v) do d[k][kk] = vv end
            else
                d[k] = v
            end
        elseif type(v) == "table" then
            if type(d[k]) ~= "table" then d[k] = {} end
            for kk, vv in pairs(v) do if d[k][kk] == nil then d[k][kk] = vv end end
        end
    end
    if type(d.saved) ~= "table" then d.saved = nil end
    return d
end

local function say(msg) if ns.db().chat then print(PREFIX .. msg) end end

-- Addon lookup: C_AddOns on new clients, old global functions otherwise.
local function addonAPI()
    if C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetAddOnInfo and C_AddOns.IsAddOnLoaded then return C_AddOns end
    if _G and _G.GetNumAddOns and _G.GetAddOnInfo and _G.IsAddOnLoaded then return _G end
    return nil
end

local function isAddonLoaded(name)
    local api = addonAPI()
    if not api then return false end
    local ok, loaded = pcall(api.IsAddOnLoaded, name)
    return ok and loaded == true
end
ns.isAddonLoaded = isAddonLoaded

-- ForeverVisuals "Protect Values" re-applies its stored grass, weather and object values after
-- graphics changes. When it is on, a newer ForeverVisuals value chosen inside a city is kept.
local function foreverVisualsProtectOn()
    if not isAddonLoaded("ForeverVisuals") then return false end
    return type(ForeverVisualsDB) == "table" and ForeverVisualsDB.reapply == true
end
ns.foreverVisualsProtectOn = foreverVisualsProtectOn

function ns.version()
    local api = addonAPI()
    local get = api and api.GetAddOnMetadata
    if not get then get = GetAddOnMetadata end
    if get then
        local ok, v = pcall(get, ADDON, "Version")
        if ok and type(v) == "string" and v ~= "" then return v end
    end
    return "?"
end

local function oldAddonName(s)
    if type(s) ~= "string" then return false end
    s = string.lower(s):gsub("[^%w]", "")
    return s == "citymode" or s == "modociudad"
end

local function findConflictAddon()
    local api = addonAPI()
    if not api then return nil end
    local okNum, num = pcall(api.GetNumAddOns)
    if not okNum or type(num) ~= "number" then return nil end
    for i = 1, num do
        local okInfo, name, title = pcall(api.GetAddOnInfo, i)
        if okInfo and (oldAddonName(name) or oldAddonName(title)) then
            local okLoad, loaded = pcall(api.IsAddOnLoaded, i)
            if okLoad and loaded then return name or title end
        end
    end
    return nil
end

local conflictAddon
ns.conflictAddon = nil

local function conflictText()
    local name = conflictAddon or L("An old addon", "Un addon antiguo")
    return L(name .. " is also loaded. WildCity is off. Remove the old addon and reload.",
        name .. " también está cargado. WildCity está desactivado. Quita el addon antiguo y recarga.")
end

-- Map and zone helpers.
local function currentZone()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local zone = GetZoneText and GetZoneText() or nil
    local subzone = GetSubZoneText and GetSubZoneText() or nil
    return map, zone, subzone
end

local function capitalForZone(zone)
    if type(zone) ~= "string" then return nil end
    local lz = string.lower(zone)
    for _, c in ipairs(ns.CAPITALS) do
        if string.lower(c.name) == lz then return c end
        for _, alias in ipairs(c.aliases or {}) do
            if alias == lz then return c end
        end
    end
    return nil
end

-- extraZones is a list of { id = mapID or nil, name = zone name or nil }.
local function findExtraZone(d, map, zone)
    local lz = type(zone) == "string" and string.lower(zone) or nil
    for i, z in ipairs(d.extraZones) do
        if (map ~= nil and z.id == map) or (lz and type(z.name) == "string" and string.lower(z.name) == lz) then
            return i, z
        end
    end
    return nil
end

-- Returns "capital", "extra" or nil, plus map, zone, subzone, for the current player location.
local function detectZone()
    local d = ns.db()
    local map, zone, subzone = currentZone()
    if map ~= nil and d.capitals[map] ~= nil then
        if d.capitals[map] then return "capital", map, zone, subzone end
        return nil, map, zone, subzone
    end
    if map ~= nil then
        local _, z = findExtraZone(d, map, nil)
        if z then return "extra", map, zone, subzone end
    end
    -- Fallback by zone name if the map lookup returned nothing or an unknown map ID.
    local cap = capitalForZone(zone)
    if cap then
        if d.capitals[cap.id] then return "capital", map, zone, subzone end
        return nil, map, zone, subzone
    end
    if zone then
        local _, z = findExtraZone(d, nil, zone)
        if z then return "extra", map, zone, subzone end
    end
    return nil, map, zone, subzone
end

ns.detectZone = detectZone

-- Spy helpers. Spy's EnableSpy(value, changeDisplay, hideEnabledMessage) sets profile.Enabled
-- and starts or stops its unit scanner. While WildCity owns the pause, any outside call to
-- EnableSpy means the player (or another addon) took control of Spy, so WildCity lets go.
local function spyLoaded()
    return Spy and Spy.EnableSpy and Spy.db and Spy.db.profile ~= nil
end

local function spyEnabled()
    return spyLoaded() and Spy.db.profile.Enabled == true
end

local spyHooked, spyOriginalEnable = false, nil

local function hookSpy()
    if spyHooked or not spyLoaded() then return end
    spyHooked = true
    spyOriginalEnable = Spy.EnableSpy
    Spy.EnableSpy = function(self, enable, changeDisplay, hideEnabledMessage)
        if not ns._spyInternal and ns.db().spyPaused then
            ns.db().spyPaused = nil
            ns.db().spyHandoff = true   -- player took control of Spy by hand
            if ns.panelRefresh then ns.panelRefresh() end
        end
        return spyOriginalEnable(self, enable, changeDisplay, hideEnabledMessage)
    end
end

local function setSpy(enable)
    if not spyLoaded() then return false end
    hookSpy()
    ns._spyInternal = true
    local ok = pcall(function()
        if spyHooked then
            return spyOriginalEnable(Spy, enable, false, true)
        end
        return Spy:EnableSpy(enable, false, true)
    end)
    ns._spyInternal = false
    return ok
end

local function resumeSpy()
    local d = ns.db()
    if not d.spyPaused then return end
    -- Only resume Spy if WildCity paused it and it is still off. If the player turned Spy back
    -- on inside the city, leave it on.
    if spyLoaded() and not spyEnabled() then setSpy(true) end
    d.spyPaused = nil
end

-- Pause Spy only if it is on and WildCity does not own the pause yet. Shared by capital mode and
-- Adaptive Graphics (Major City situation).
local function pauseSpy()
    local d = ns.db()
    if not d.pauseSpy then return false end
    if d.spyPaused and spyEnabled() then d.spyPaused = nil end
    if not d.spyPaused and spyEnabled() then
        if setSpy(false) then d.spyPaused = true; return true end
    end
    return false
end
ns.pauseSpy = pauseSpy
ns.resumeSpy = resumeSpy

-- CVar preset handling.
local function activeCvarList()
    local d = ns.db()
    local list, wanted = {}, {}
    for i = 1, #ns.CVARS - 1 do
        local cvar = ns.CVARS[i]
        list[#list + 1] = cvar
        wanted[cvar] = true
    end
    for _, def in ipairs(ns.EXTRA_DEFS) do
        if d.extras[def.flag] then
            for _, cvar in ipairs(defCvars(def)) do
                list[#list + 1] = cvar
                wanted[cvar] = true
            end
        end
    end
    local last = ns.CVARS[#ns.CVARS]
    list[#list + 1] = last
    wanted[last] = true
    return list, wanted
end

local function ownCvarOrder()
    local list = {}
    for i = 1, #ns.CVARS - 1 do list[#list + 1] = ns.CVARS[i] end
    for _, def in ipairs(ns.EXTRA_DEFS) do
        for _, cvar in ipairs(defCvars(def)) do list[#list + 1] = cvar end
    end
    list[#list + 1] = ns.CVARS[#ns.CVARS]
    return list
end

local function allCvarOrder()
    local list = ownCvarOrder()
    for _, cvar in ipairs(SIDE_EFFECT_CVARS) do list[#list + 1] = cvar end
    return list
end

-- Incremented on every apply/restore so a delayed restore check can tell that the state changed.
local generation = 0

local function apply()
    generation = generation + 1
    local d = ns.db()
    if type(d.saved) ~= "table" then d.saved = {} end
    local list, wanted = activeCvarList()
    -- Save each value the first time WildCity changes it.
    for _, cvar in ipairs(list) do
        if d.saved[cvar] == nil then
            local current = GetCVar(cvar)
            if current ~= nil then d.saved[cvar] = current end
        end
    end
    -- Save linked values before any SetCVar, because the preset sliders rewrite them right away.
    -- They stay in wanted, so the optional-setting cleanup below does not restore them mid-city.
    for _, cvar in ipairs(SIDE_EFFECT_CVARS) do
        wanted[cvar] = true
        if d.saved[cvar] == nil then
            local current = GetCVar(cvar)
            if current ~= nil then d.saved[cvar] = current end
        end
    end
    -- If an optional setting was just turned off in city mode, put its value back now.
    for cvar, old in pairs(d.saved) do
        if not wanted[cvar] then
            SetCVar(cvar, tostring(old))
            d.saved[cvar] = nil
        end
    end
    for _, cvar in ipairs(list) do
        local target = d.city[cvar]
        if d.saved[cvar] ~= nil and target ~= nil then
            SetCVar(cvar, tostring(target))
        end
    end
    if d.pauseSpy then
        pauseSpy()
    elseif d.spyPaused then
        resumeSpy()
    end
end

local function restore()
    generation = generation + 1
    local gen = generation
    local d = ns.db()
    local sideRestore = {}
    if type(d.saved) == "table" then
        -- Read linked values before restoring the presets: restoring a preset also makes the
        -- engine rewrite them, and ForeverVisuals may have chosen a newer value in the city.
        local protect = foreverVisualsProtectOn()
        local sideValues = {}
        for _, cvar in ipairs(SIDE_EFFECT_CVARS) do
            local old = d.saved[cvar]
            if old ~= nil then
                local current = GetCVar(cvar)
                if protect and current ~= nil and current ~= old then
                    sideValues[cvar] = current
                else
                    sideValues[cvar] = old
                end
            end
        end
        for _, cvar in ipairs(ownCvarOrder()) do
            local old = d.saved[cvar]
            if old ~= nil then
                SetCVar(cvar, tostring(old))
                d.saved[cvar] = nil
            end
        end
        for _, cvar in ipairs(SIDE_EFFECT_CVARS) do
            local value = sideValues[cvar]
            if value ~= nil then
                SetCVar(cvar, tostring(value))
                sideRestore[cvar] = value
            end
            d.saved[cvar] = nil
        end
        for cvar, old in pairs(d.saved) do
            SetCVar(cvar, tostring(old))
        end
    end
    d.saved = nil
    d.spyHandoff = nil
    if d.spyPaused then resumeSpy() end
    if next(sideRestore) and C_Timer and C_Timer.After then
        -- The engine and ForeverVisuals can rewrite linked CVars shortly after a graphics change
        -- (ForeverVisuals checks 0.5 s later). Set the restored values once more after that.
        C_Timer.After(0.7, function()
            if generation ~= gen then return end
            for cvar, value in pairs(sideRestore) do
                SetCVar(cvar, tostring(value))
            end
        end)
    end
end

ns.active = false
ns.preview = false
local pending = false

local function adaptiveOn()
    local d = ns.db()
    return d.adaptive ~= nil and d.adaptive.enabled == true
end

function ns.statusText()
    local d = ns.db()
    if conflictAddon then return conflictText() end
    if adaptiveOn() then
        local FT = ns.FT
        local sit = FT and FT.db and FT.db.activeSituation
        local name = sit and FT.SIT_BY_ID and FT.SIT_BY_ID[sit] and FT.SIT_BY_ID[sit].name or L("open world", "mundo abierto")
        return L("adaptive graphics on: ", "gráficos adaptativos activados: ") .. tostring(name) .. "."
    end
    if ns.preview then
        return L("normal graphics on for now (temporary).", "gráficos normales activados por ahora (temporal).")
    end
    if pending and (d.lowMode or (d.enabled and detectZone() ~= nil)) then
        return L("change waits for combat to end.", "el cambio espera a que termine el combate.")
    end
    if ns.active then
        local parts = {}
        if d.lowMode then
            parts[#parts + 1] = L("low mode on: city graphics now.", "modo bajo activado: ahora gráficos de ciudad.")
        else
            parts[#parts + 1] = L("in a chosen zone: city graphics now.", "en una zona elegida: ahora gráficos de ciudad.")
        end
        if d.spyPaused then parts[#parts + 1] = L("Spy paused.", "Spy en pausa.") end
        return table.concat(parts, " ")
    end
    return L("normal settings now.", "ahora con tus ajustes normales.")
end

-- Called by ns.update in adaptive mode. Applies a queued need after combat and runs zone checks.
function ns.adaptiveUpdate()
    local FT = ns.FT
    if not FT or not FT.IsEnabled() then return end
    if InCombatLockdown() then return end
    if FT.pending then
        local p = FT.pending
        FT.pending = nil
        if p and p.id then
            if FT.adapt then FT.adapt.pendingDir = nil end
            FT.ApplySituation(p.id, p.reason)
            return
        end
    end
    if FT.AdaptiveOnCombatEnd then FT.AdaptiveOnCombatEnd() end
    FT.CheckSituation()
end

-- Saved values left by capital mode while adaptive mode is on belong to the player. Put them
-- back so the adaptive original snapshot and the profiles start from the player's own settings.
function ns.restoreStaleCapital()
    local d = ns.db()
    if adaptiveOn() and (d.saved or d.spyPaused) then
        ns.active = false
        restore()
        generation = generation + 1
    end
end

-- An optional extra saving was changed in the settings panel. Regenerate the adaptive profiles
-- and refresh the active situation so the change takes effect at once.
function ns.onExtrasChanged(flag, on)
    local d = ns.db()
    local FT = ns.FT
    if adaptiveOn() and FT and FT.db then
        if flag == "nameplates" and not on and FT.RestoreNameplates then FT.RestoreNameplates() end
        FT.Regenerate()
        local sit = FT.db.activeSituation
        if sit then FT.ApplySituation(sit, "manual") end
    end
    ns.update(true)
    if ns.panelRefresh then ns.panelRefresh() end
end

-- Turn Adaptive Graphics on or off. The two engines never run together: turning adaptive on first
-- puts capital mode's saved values back, and turning it off restores the original settings and
-- hands control back to capital mode.
function ns.setAdaptiveEnabled(on)
    local d = ns.db()
    local FT = ns.FT
    on = on and true or false
    if conflictAddon then print(PREFIX .. conflictText()); return end
    if on and not FT then return end
    if on and FT.StandaloneLoaded() then
        print(PREFIX .. L("WoW Forever Adaptive Graphics is also loaded. Turn it off or remove it first.",
            "WoW Forever Adaptive Graphics también está cargado. Desactívalo o quítalo primero."))
        if ns.panelRefresh then ns.panelRefresh() end
        return
    end
    if (d.adaptive.enabled == true) == on then return end
    if on then
        ns.preview = false
        pending = false
        if ns.active or d.saved or d.spyPaused then
            ns.active = false
            restore()
            generation = generation + 1   -- cancel capital mode's delayed side-CVar re-check
        end
        d.spyHandoff = nil
        d.adaptive.enabled = true
        if not FT.Start() then
            d.adaptive.enabled = false
            ns.update()
        end
    else
        d.adaptive.enabled = false
        FT.Stop()
        ns.update()
    end
    if ns.panelRefresh then ns.panelRefresh() end
end

-- force: re-apply the preset even if already active (used by the options panel).
function ns.update(force)
    local d = ns.db()
    if d.adaptive and d.adaptive.enabled then
        if ns.adaptiveUpdate then ns.adaptiveUpdate() end
        return
    end
    if InCombatLockdown() then pending = true; return end -- graphics/Spy changes wait for combat to end
    pending = false
    if conflictAddon then
        if ns.active or d.saved or d.spyPaused then
            restore()
            ns.active = false
            if ns.panelRefresh then ns.panelRefresh() end
        end
        return
    end
    local eligible = d.lowMode or (d.enabled and detectZone() ~= nil)
    local changed = false
    if ns.preview and not eligible then
        ns.preview = false
        changed = true
    end
    local want = eligible and not ns.preview
    if want and (force or not ns.active) then
        local was = ns.active
        apply()
        ns.active = true
        changed = true
        if not was then
            local msg
            if d.lowMode then
                msg = L("low mode: city graphics", "modo bajo: gráficos de ciudad")
            else
                local kind = detectZone()
                if kind == "extra" then
                    msg = L("extra zone: city graphics", "zona extra: gráficos de ciudad")
                else
                    msg = L("capital: city graphics", "capital: gráficos de ciudad")
                end
            end
            msg = msg .. (d.spyPaused and L(", Spy paused.", " y Spy en pausa.") or ".")
            say(msg)
        end
    elseif not want and (ns.active or d.saved or d.spyPaused) then
        restore()
        ns.active = false
        changed = true
        if ns.preview then
            say(L("normal graphics on for now. Press the key again to go back.",
                "gráficos normales activados por ahora. Pulsa la tecla otra vez para volver."))
        else
            say(L("your usual settings restored.", "tus ajustes de siempre restaurados."))
        end
    end
    if changed and ns.panelRefresh then ns.panelRefresh() end
end

-- Print a conflict warning and restore any values WildCity saved before, so an old addon running
-- beside WildCity cannot leave the player's own settings stranded.
local function checkConflict()
    conflictAddon = findConflictAddon()
    ns.conflictAddon = conflictAddon
    if conflictAddon then
        local d = ns.db()
        if d.saved or d.spyPaused then restore() end
        ns.active = false
        print(PREFIX .. conflictText())
    end
    if ns.panelRefresh then ns.panelRefresh() end
    return conflictAddon
end

-- Extra zones: add or remove the current zone from the trigger list.
local function capitalAt(map, zone)
    if map ~= nil then
        for _, c in ipairs(ns.CAPITALS) do
            if c.id == map then return c end
        end
    end
    return capitalForZone(zone)
end

function ns.addCurrentZone()
    local d = ns.db()
    local map, zone = currentZone()
    if map == nil and not zone then
        print(PREFIX .. L("no zone detected here.", "no se detecta ninguna zona aquí."))
        return false
    end
    if capitalAt(map, zone) then
        print(PREFIX .. L("this is a capital; use the Capitals list.", "esta es una capital; usa la lista de Capitales."))
        return false
    end
    if findExtraZone(d, map, zone) then
        print(PREFIX .. L("this zone is already in the extra list.", "esta zona ya está en la lista extra."))
        return false
    end
    local entry = { id = map, name = zone or (L("Map ", "Mapa ") .. tostring(map)) }
    table.insert(d.extraZones, entry)
    print(PREFIX .. L("extra zone added: ", "zona extra añadida: ") .. entry.name)
    if ns.panelRefresh then ns.panelRefresh() end
    ns.update()
    return true
end

function ns.removeCurrentZone()
    local d = ns.db()
    local map, zone = currentZone()
    local idx, entry = findExtraZone(d, map, zone)
    if not idx then
        print(PREFIX .. L("this zone is not in the extra list.", "esta zona no está en la lista extra."))
        return false
    end
    table.remove(d.extraZones, idx)
    local label = entry.name or (map and (L("Map ", "Mapa ") .. tostring(map))) or L("zone", "zona")
    print(PREFIX .. L("extra zone removed: ", "zona extra quitada: ") .. tostring(label))
    if ns.panelRefresh then ns.panelRefresh() end
    ns.update()
    return true
end

-- Manual low mode anywhere (independent of the capital trigger).
local function adaptiveBusyMsg()
    return L("Adaptive graphics is on. Use /wildcity adaptive off to go back to capital mode.",
        "Los gráficos adaptativos están activados. Usa /wildcity adaptive off para volver al modo capital.")
end

function ns.setLowMode(on)
    if conflictAddon then print(PREFIX .. conflictText()); return end
    if adaptiveOn() then print(PREFIX .. adaptiveBusyMsg()); return end
    local d = ns.db()
    on = on and true or false
    if d.lowMode == on then
        print(PREFIX .. (on and L("low mode is already on.", "el modo bajo ya está activado.")
            or L("low mode is already off.", "el modo bajo ya está desactivado.")))
        return
    end
    d.lowMode = on
    ns.preview = false
    print(PREFIX .. (on and L("low mode on (any zone).", "modo bajo activado (cualquier zona).")
        or L("low mode off.", "modo bajo desactivado.")))
    if ns.panelRefresh then ns.panelRefresh() end
    ns.update()
end

function ns.toggleLowMode()
    if conflictAddon then print(PREFIX .. conflictText()); return end
    ns.setLowMode(not ns.db().lowMode)
end

-- Temporary normal graphics: restores the player's values while preview is on, then puts the
-- chosen low preset back when toggled off. It clears itself when the player leaves the zone.
function ns.setPreview(on)
    if conflictAddon then print(PREFIX .. conflictText()); return end
    if adaptiveOn() then print(PREFIX .. adaptiveBusyMsg()); return end
    local d = ns.db()
    on = on and true or false
    if on and not ns.preview then
        local eligible = d.lowMode or (d.enabled and detectZone() ~= nil)
        if not eligible then
            print(PREFIX .. L("WildCity is not lowering your graphics now.", "WildCity no está bajando tus gráficos ahora."))
            return
        end
    end
    if ns.preview == on then return end
    ns.preview = on
    if ns.panelRefresh then ns.panelRefresh() end
    ns.update()
end

function ns.togglePreview()
    if conflictAddon then print(PREFIX .. conflictText()); return end
    ns.setPreview(not ns.preview)
end

-- One paste for bug reports: prints even when chat messages are off.
function ns.debugReport()
    local d = ns.db()
    local kind, map, zone, subzone = detectZone()
    local lines = {}
    local function add(fmt, ...) lines[#lines + 1] = string.format(fmt, ...) end
    local fps = "?"
    if GetFPS then
        local ok, v = pcall(GetFPS)
        if ok then fps = tostring(v) end
    end
    add("version=%s enabled=%s active=%s lowMode=%s preview=%s conflict=%s pending=%s",
        tostring(ns.version()), tostring(d.enabled == true), tostring(ns.active == true),
        tostring(d.lowMode == true), tostring(ns.preview == true), tostring(conflictAddon or "none"), tostring(pending))
    add("zone=%q map=%s subzone=%q trigger=%s fps=%s",
        tostring(zone or ""), tostring(map or "nil"), tostring(subzone or ""), tostring(kind or "none"), fps)
    add("spy loaded=%s enabled=%s paused=%s",
        tostring(spyLoaded() == true), tostring(spyEnabled()), tostring(d.spyPaused == true))
    local fvLoaded = isAddonLoaded("ForeverVisuals")
    local fvProtect = fvLoaded and type(ForeverVisualsDB) == "table" and ForeverVisualsDB.reapply == true
    add("foreverVisuals loaded=%s protect=%s", tostring(fvLoaded), tostring(fvProtect))
    if ns.FT then
        local FT = ns.FT
        local ad = d.adaptive or {}
        local sit = ad.activeSituation
        local prof = sit and FT.profiles and FT.profiles[sit]
        add("adaptive enabled=%s autoSwitch=%s live=%s situation=%s profile=%s step=%s standalone=%s",
            tostring(ad.enabled == true), tostring(ad.autoSwitch == true), tostring(ad.adaptive == true),
            tostring(FT.currentSituation or "none"),
            tostring(sit or "none") .. (prof and ("@" .. tostring(prof.level)) or ""),
            tostring(FT.adapt and FT.adapt.depth or 0), tostring(FT.StandaloneLoaded and FT.StandaloneLoaded() or false))
    end
    local cvars = {}
    for _, cvar in ipairs(allCvarOrder()) do
        local current = GetCVar(cvar)
        local saved = d.saved and d.saved[cvar]
        cvars[#cvars + 1] = string.format("%s=%s,saved=%s", cvar, tostring(current or "nil"), tostring(saved or "-"))
    end
    add("cvars: %s", table.concat(cvars, "; "))
    local extras = {}
    for _, def in ipairs(ns.EXTRA_DEFS) do
        extras[#extras + 1] = def.flag .. "=" .. tostring(d.extras[def.flag] == true)
    end
    add("extras: %s", table.concat(extras, " "))
    local zones = {}
    for _, z in ipairs(d.extraZones) do
        zones[#zones + 1] = string.format("%s (map %s)", tostring(z.name or "?"), tostring(z.id or "?"))
    end
    add("extraZones: %s", #zones > 0 and table.concat(zones, ", ") or "none")
    return lines
end

-- Print the bug report lines. Shared by the slash command and the settings button.
function ns.printDebug()
    for _, line in ipairs(ns.debugReport()) do print(PREFIX .. "debug: " .. line) end
end

-- Events.
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("ZONE_CHANGED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        checkConflict()
        return
    end
    local dd = ns.db()
    if event == "PLAYER_REGEN_ENABLED" and not pending and not (dd.adaptive and dd.adaptive.enabled) then return end
    -- map data can lag a moment after loading screens
    C_Timer.After(event == "PLAYER_ENTERING_WORLD" and 2 or 0.2, function() ns.update() end)
end)

-- Key binding labels (Bindings.xml sends the key to the slash handler below).
BINDING_HEADER_WILDCITY = "WildCity"
BINDING_NAME_WILDCITY_LOWMODE = L("WildCity: toggle low mode anywhere", "WildCity: activar o desactivar modo bajo en cualquier zona")
BINDING_NAME_WILDCITY_NORMAL = L("WildCity: show normal graphics for a moment", "WildCity: mostrar gráficos normales un momento")

SLASH_WILDCITY1 = "/wildcity"
SLASH_WILDCITY2 = "/wc"
-- old CityMode commands still work after the rename
SLASH_WILDCITY3 = "/citymode"
SLASH_WILDCITY4 = "/cm"

local function printHelp()
    local lines = {
        L("/wildcity - open settings", "/wildcity - abrir ajustes"),
        L("/wildcity on | off | toggle - automatic capital mode", "/wildcity on | off | toggle - modo automático en capitales"),
        L("/wildcity status - current state", "/wildcity status - estado actual"),
        L("/wildcity low [on|off] - low mode in any zone", "/wildcity low [on|off] - modo bajo en cualquier zona"),
        L("/wildcity normal [on|off] - show normal graphics for now", "/wildcity normal [on|off] - mostrar gráficos normales por ahora"),
        L("/wildcity add | remove - add or remove the current zone", "/wildcity add | remove - añadir o quitar la zona actual"),
        L("/wildcity adaptive on | off | window - situation profiles for open world, city, dungeon, raid, PvP", "/wildcity adaptive on | off | window - perfiles por situación: mundo, ciudad, mazmorra, banda, JcJ"),
        L("/wildcity adaptive bench [seconds] | apply [situation] | restore | wizard - adaptive tools", "/wildcity adaptive bench [segundos] | apply [situación] | restore | wizard - herramientas adaptativas"),
        L("/wildcity debug - print data for a bug report", "/wildcity debug - mostrar datos para un informe de error"),
    }
    for _, line in ipairs(lines) do print(PREFIX .. line) end
end

local function parseOnOff(value)
    if value == "on" then return true end
    if value == "off" then return false end
    return nil
end

SlashCmdList.WILDCITY = function(msg)
    local d = ns.db()
    msg = strtrim(msg or ""):lower()
    local cmd, rest = msg:match("^(%S+)%s*(.*)$")
    if not cmd then
        ns.openOptions()
    elseif cmd == "toggle" or cmd == "on" or cmd == "off" then
        if conflictAddon then print(PREFIX .. conflictText()); return end
        if adaptiveOn() then print(PREFIX .. adaptiveBusyMsg()); return end
        ns.preview = false
        if cmd == "toggle" then d.enabled = not d.enabled else d.enabled = (cmd == "on") end
        if not d.enabled then d.lowMode = false end
        print(PREFIX .. (d.enabled and L("enabled.", "activado.") or L("disabled.", "desactivado.")))
        if ns.panelRefresh then ns.panelRefresh() end
        ns.update()
    elseif cmd == "status" or cmd == "estado" then
        if conflictAddon then
            print(PREFIX .. conflictText())
        else
            print(PREFIX .. (d.enabled and L("enabled", "activado") or L("disabled", "desactivado")) .. ", " .. ns.statusText())
        end
    elseif cmd == "low" or cmd == "bajo" then
        local on = parseOnOff(rest)
        if on == nil and rest ~= "" then printHelp() else ns.setLowMode(on == nil and not d.lowMode or on) end
    elseif cmd == "normal" then
        local on = parseOnOff(rest)
        if on == nil and rest ~= "" then printHelp() else ns.setPreview(on == nil and not ns.preview or on) end
    elseif cmd == "add" or cmd == "añadir" then
        ns.addCurrentZone()
    elseif cmd == "remove" or cmd == "quitar" then
        ns.removeCurrentZone()
    elseif cmd == "adaptive" then
        local FT = ns.FT
        if rest == "on" then
            ns.setAdaptiveEnabled(true)
        elseif rest == "off" then
            ns.setAdaptiveEnabled(false)
        elseif rest == "" or rest == "window" then
            if conflictAddon then print(PREFIX .. conflictText())
            elseif FT and FT.UI and FT.UI.Toggle then FT.UI.Toggle()
            else printHelp() end
        elseif FT and FT.RunCommand then
            FT.RunCommand(rest)
        else
            printHelp()
        end
    elseif cmd == "debug" then
        ns.printDebug()
    elseif cmd == "help" or cmd == "ayuda" then
        printHelp()
    else
        ns.openOptions()
    end
end
