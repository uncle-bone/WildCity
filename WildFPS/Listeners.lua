local _, ns = ...

-- ---------------------------------------------------------------------------
-- Listener names for the events seen on a hitch.
-- Sources: the AceEvent-3.0 registry, the EventRegistry callback tables, and
-- registrations hooked after load (EventRegistry / CallbackRegistryMixin).
-- Frame:RegisterEvent handlers are not listed: the client has no registry to
-- read them from.
-- ---------------------------------------------------------------------------

local Listeners = {}
ns.Listeners = Listeners

local live = {}
local addonSet, addonCacheAt

local function loadedAddon(C, i, name)
    if type(C.IsAddOnLoaded) ~= "function" then return false end
    local ok, a, b, c = pcall(C.IsAddOnLoaded, i)
    if ok and (a == true or b == true or c == true) then return true end
    if name ~= nil then
        local ok2, a2, b2, c2 = pcall(C.IsAddOnLoaded, name)
        if ok2 and (a2 == true or b2 == true or c2 == true) then return true end
    end
    return false
end

local function refreshAddons()
    local now = GetTime()
    if addonSet and (now - (addonCacheAt or 0)) < 60 then return end
    local set = {}
    local C = rawget(_G, "C_AddOns")
    if type(C) == "table" and type(C.GetNumAddOns) == "function" then
        local ok, n = pcall(C.GetNumAddOns)
        if ok and type(n) == "number" then
            for i = 1, n do
                local okI, name = pcall(C.GetAddOnInfo, i)
                if okI and type(name) == "string" and name ~= "" then
                    if loadedAddon(C, i, name) then set[name] = true end
                end
            end
        end
    end
    addonSet, addonCacheAt = set, now
end

local function parseSource(src)
    if type(src) ~= "string" then return nil end
    local folder = src:match("AddOns[\\/]([^\\/]+)[\\/]")
    if not folder or folder:match("^Blizzard_") then return nil end
    return folder
end

local function addonFromFunction(fn)
    if type(fn) ~= "function" then return nil end
    local dbg = rawget(_G, "debug")
    if type(dbg) ~= "table" or type(dbg.getinfo) ~= "function" then return nil end
    local ok, info = pcall(dbg.getinfo, fn, "S")
    if ok and type(info) == "table" then
        return parseSource(info.source or info.short_src)
    end
    return nil
end

local function addonFromOwner(owner, fn)
    refreshAddons()
    local set = addonSet or {}
    if type(owner) == "table" then
        local keys = { "baseName", "addonName", "moduleName", "name", "title" }
        for i = 1, #keys do
            local v = owner[keys[i]]
            if type(v) == "string" and set[v] then return v end
        end
    elseif type(owner) == "string" and set[owner] then
        return owner
    end
    local fromFn = addonFromFunction(fn)
    if fromFn and fromFn ~= ns.ADDON then return fromFn end
    return nil
end

local function addTo(map, event, addon)
    if type(event) ~= "string" or type(addon) ~= "string" or addon == "" or addon == ns.ADDON then return end
    local set = map[event]
    if not set then set = {}; map[event] = set end
    set[addon] = true
end

local function addonFromStack()
    local dbg = rawget(_G, "debug")
    if type(dbg) ~= "table" or type(dbg.getinfo) ~= "function" then return nil end
    for level = 4, 14 do
        local ok, info = pcall(dbg.getinfo, level, "S")
        if not ok or type(info) ~= "table" then break end
        local folder = parseSource(info.source or info.short_src)
        if folder and folder ~= ns.ADDON then return folder end
    end
    return nil
end

local function recordLive(event, fn, owner)
    local addon = addonFromOwner(owner, fn) or addonFromStack()
    if not addon or addon == ns.ADDON then return end
    local set = live[event]
    if not set then set = {}; live[event] = set end
    set[addon] = true
end

-- Who listens to these events. Returns { [event] = { addon names, max 6 } }
-- or nil when nobody is found. Own addon is excluded.
function Listeners:Collect(names)
    local wanted = {}
    for i = 1, #(names or {}) do
        if type(names[i]) == "string" then wanted[names[i]] = true end
    end
    local map = {}

    local LS = rawget(_G, "LibStub")
    if type(LS) == "function" or (type(LS) == "table" and getmetatable(LS) and getmetatable(LS).__call) then
        local ok, AceEvent = pcall(function() return LS("AceEvent-3.0", true) end)
        local reg = ok and type(AceEvent) == "table" and type(AceEvent.events) == "table" and AceEvent.events.events
        if type(reg) == "table" then
            for event, targets in pairs(reg) do
                if wanted[event] and type(targets) == "table" then
                    for target, wrapped in pairs(targets) do
                        local name = addonFromOwner(target, wrapped)
                        if name then addTo(map, event, name) end
                    end
                end
            end
        end
    end

    local ER = rawget(_G, "EventRegistry")
    if type(ER) == "table" and type(ER.GetCallbackTables) == "function" then
        local ok, tables = pcall(ER.GetCallbackTables, ER)
        if ok and type(tables) == "table" then
            for _, cbTable in pairs(tables) do
                if type(cbTable) == "table" then
                    for event, owners in pairs(cbTable) do
                        if wanted[event] and type(owners) == "table" then
                            for owner, fn in pairs(owners) do
                                local name = addonFromOwner(owner, fn)
                                if name then addTo(map, event, name) end
                            end
                        end
                    end
                end
            end
        end
    end

    for event in pairs(wanted) do
        local set = live[event]
        if set then
            for addon in pairs(set) do addTo(map, event, addon) end
        end
    end

    local out
    for event, set in pairs(map) do
        local list = {}
        for name in pairs(set) do list[#list + 1] = name end
        table.sort(list, function(a, b) return a:lower() < b:lower() end)
        while #list > 6 do table.remove(list) end
        if #list > 0 then
            out = out or {}
            out[event] = list
        end
    end
    return out
end

-- From a hitch's event list ({ { name = ... }, ... }) take up to maxEvents.
function Listeners:ForEvents(eventList, maxEvents)
    local names = {}
    local n = math.min(#(eventList or {}), maxEvents or 4)
    for i = 1, n do
        local e = eventList[i]
        local name = type(e) == "table" and e.name or e
        if type(name) == "string" then names[#names + 1] = name end
    end
    if #names == 0 then return nil end
    return self:Collect(names)
end

-- Installed once at login. Registrations made after this point are kept in
-- `live`, so the report sees listeners that register late.
function Listeners:Install()
    if self.installed then return end
    self.installed = true
    local hook = rawget(_G, "hooksecurefunc")
    if type(hook) ~= "function" then return end

    local ER = rawget(_G, "EventRegistry")
    if type(ER) == "table" then
        local methods = { "RegisterCallback", "RegisterFrameEventAndCallback", "RegisterFrameEventAndCallbackWithHandle" }
        for i = 1, #methods do
            local m = methods[i]
            if type(ER[m]) == "function" then
                pcall(hook, ER, m, function(_, event, fn, owner)
                    recordLive(event, fn, owner)
                end)
            end
        end
    end

    local CRM = rawget(_G, "CallbackRegistryMixin")
    if type(CRM) == "table" and type(CRM.RegisterCallback) == "function" then
        pcall(hook, CRM, "RegisterCallback", function(_, event, fn, owner)
            recordLive(event, fn, owner)
        end)
    end
end

-- For a harness: forget live registrations and hooks.
function Listeners:Reset()
    live = {}
    addonSet, addonCacheAt = nil, nil
    self.installed = false
end
