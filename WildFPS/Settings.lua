local _, ns = ...

-- ---------------------------------------------------------------------------
-- Read-only snapshot of game settings that colour a stutter report.
-- This file never calls SetCVar and never changes a setting.
-- ---------------------------------------------------------------------------

local _pcall, _type, _tostring = pcall, type, tostring

local Settings = {}
ns.Settings = Settings

local cache

local function ReadCVar(name)
    local C = rawget(_G, "C_CVar")
    if _type(C) == "table" and _type(C.GetCVar) == "function" then
        local ok, v = _pcall(C.GetCVar, name)
        if ok and _type(v) == "string" and v ~= "" then return v end
    end
    if _type(GetCVar) == "function" then
        local ok, v = _pcall(GetCVar, name)
        if ok and _type(v) == "string" and v ~= "" then return v end
    end
    return nil
end

function Settings:Invalidate()
    cache = nil
end

-- { at = now, items = { { label = ..., cvar = ..., value = ... }, ... } }
function Settings:GetSnapshot()
    local now = GetTime()
    if cache and (now - cache.at) < 5 then return cache end

    local items = {}
    local function addItem(label, cvar, optional)
        local v = ReadCVar(cvar)
        if v == nil then
            if optional then return end
            v = "unavailable"
        end
        items[#items + 1] = { label = label, cvar = cvar, value = _tostring(v):sub(1, 64) }
    end

    addItem("Graphics API", "gxApi", false)
    addItem("View Distance", "farclip", false)
    addItem("Projected Textures", "projectedTextures", false)
    addItem("Advanced Combat Logging", "AdvancedCombatLogging", false)
    addItem("Max FPS (foreground)", "maxFPS", false)
    addItem("Max FPS (background)", "maxFPSBk", false)

    -- Window mode is derived from two binary CVars; read only.
    local win, maxi = ReadCVar("gxWindow"), ReadCVar("gxMaximize")
    local mode = "unavailable"
    if win == nil then
        -- Some clients do not expose gxWindow. Say so; do not guess.
        if maxi ~= nil then
            mode = "not readable: gxWindow missing on this client (gxMaximize=" .. _tostring(maxi) .. ")"
        end
    else
        if win == "0" then
            mode = "Fullscreen (gxWindow=0)"
        elseif win == "1" and maxi == "1" then
            mode = "Windowed, maximized (gxWindow=1, gxMaximize=1)"
        elseif win == "1" then
            mode = "Windowed (gxWindow=1, gxMaximize=" .. _tostring(maxi or "?") .. ")"
        else
            mode = "unknown (gxWindow=" .. _tostring(win) .. ", gxMaximize=" .. _tostring(maxi) .. ")"
        end
    end
    items[#items + 1] = { label = "Window mode", cvar = "gxWindow/gxMaximize", value = mode }

    local fsRes, winRes = ReadCVar("gxFullscreenResolution"), ReadCVar("gxWindowedResolution")
    if fsRes or winRes then
        items[#items + 1] = {
            label = "Resolution",
            cvar = "gxFullscreenResolution/gxWindowedResolution",
            value = "fullscreen " .. _tostring(fsRes or "?") .. " / windowed " .. _tostring(winRes or "?"),
        }
    end

    -- Optional extras: shown only when this client has the CVar.
    addItem("Shadow Quality", "shadowQuality", true)
    addItem("Particle Density", "particleDensity", true)
    addItem("Environment Detail", "environmentDetail", true)

    cache = { at = now, items = items }
    return cache
end
