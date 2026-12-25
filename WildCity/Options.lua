-- WildCity options panel (Game Menu > Options > AddOns > WildCity, or /wildcity)
local ADDON, ns = ...
local L = ns.L

local panel = CreateFrame("Frame")
panel.name = "WildCity"
panel:SetSize(600, 740)
panel:Hide()

local controls = {}
local n = 0
local function uid(kind) n = n + 1; return "WildCityOpt" .. kind .. n end

local function header(text, y, x)
    local fs = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", x or 16, y)
    fs:SetText(text)
    return fs
end

local function check(text, x, y, get, set)
    local cb = CreateFrame("CheckButton", uid("Check"), panel, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x, y)
    local label = _G[cb:GetName() .. "Text"] or cb.text or cb.Text
    if not label then label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight"); label:SetPoint("LEFT", cb, "RIGHT", 2, 1) end
    label:SetText(text)
    cb.labelText = text
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    cb.refresh = function() cb:SetChecked(get()) end
    table.insert(controls, cb)
    return cb
end

local function button(text, x, y, width, onClick)
    local b = CreateFrame("Button", uid("Button"), panel, "UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT", x, y)
    b:SetWidth(width)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    b.labelText = text
    return b
end

local function slider(text, x, y, min, max, step, cvar)
    local s = CreateFrame("Slider", uid("Slider"), panel, "OptionsSliderTemplate")
    s:SetPoint("TOPLEFT", x, y)
    s:SetWidth(240)
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local name = s:GetName()
    _G[name .. "Low"]:SetText(min)
    _G[name .. "High"]:SetText(max)
    local title = _G[name .. "Text"]
    local function label(v) title:SetText(text .. ": |cffffffff" .. v .. "|r") end
    s:SetScript("OnValueChanged", function(self, v, user)
        v = math.floor(v / step + 0.5) * step
        label(v)
        if user == false then return end
        local d = ns.db()
        if d.city[cvar] ~= v then d.city[cvar] = v; ns.update(true) end
    end)
    s.refresh = function() local v = ns.db().city[cvar]; s:SetValue(v); label(v) end
    table.insert(controls, s)
    return s
end

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("WildCity")
local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
sub:SetWidth(560); sub:SetJustifyH("LEFT")
sub:SetText(L("In capital cities, lowers what weighs on WoW's main CPU core and restores your settings when you leave. Changes apply at once if you are in a chosen zone or in low mode.",
    "En las capitales baja lo que carga el núcleo principal de WoW y al salir restaura tus ajustes. Los cambios se aplican al momento si estás en una zona elegida o en modo bajo."))

local db = ns.db
local function sync() if ns.panelRefresh then ns.panelRefresh() end end
check(L("Enabled", "Activado"), 16, -68, function() return db().enabled end, function(v) db().enabled = v; ns.update() end)
check(L("Pause Spy in capitals", "Pausar Spy en las capitales"), 16, -94, function() return db().pauseSpy end, function(v) db().pauseSpy = v; ns.update(true) end)
check(L("Chat messages", "Avisos en el chat"), 16, -120, function() return db().chat end, function(v) db().chat = v end)
check(L("Low mode in any zone", "Modo bajo en cualquier zona"), 16, -146,
    function() return db().lowMode == true end,
    function(v) ns.setLowMode(v); sync() end)
check(L("Show normal graphics for now", "Mostrar gráficos normales por ahora"), 16, -172,
    function() return ns.preview == true end,
    function(v) ns.setPreview(v); sync() end)

header(L("City values", "Valores en ciudad"), -206)
slider(L("View distance", "Distancia de visión"), 24, -236, 1, 10, 1, "graphicsViewDistance")
slider(L("Environment detail", "Detalle de entorno"), 24, -280, 1, 10, 1, "graphicsEnvironmentDetail")
slider(L("Ground clutter", "Vegetación"), 24, -324, 1, 10, 1, "graphicsGroundClutter")
slider(L("Particle density", "Partículas"), 24, -368, 1, 5, 1, "graphicsParticleDensity")
slider(L("Draw distance (farclip)", "Distancia de dibujado (farclip)"), 24, -412, 1000, 7000, 500, "farclip")

header(L("Capitals", "Capitales"), -156, 320)
for i, c in ipairs(ns.CAPITALS) do
    check(c.name, 320, -184 - (i - 1) * 26, function() return db().capitals[c.id] end, function(v) db().capitals[c.id] = v; ns.update() end)
end

header(L("Extra savings (optional)", "Ahorro extra (opcional)"), -456)
for i, def in ipairs(ns.EXTRA_DEFS) do
    check(def.label, 16, -480 - (i - 1) * 26, function() return db().extras[def.flag] end, function(v)
        db().extras[def.flag] = v
        if ns.onExtrasChanged then ns.onExtrasChanged(def.flag, v) else ns.update(true) end
    end)
end

-- Extra zones: any busy place the player adds with the buttons or /wildcity add.
header(L("Extra zones", "Zonas extra"), -356, 320)
local refresh
local zoneLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
zoneLabel:SetPoint("TOPLEFT", 320, -380)
zoneLabel:SetWidth(256); zoneLabel:SetJustifyH("LEFT")
button(L("Add current zone", "Añadir zona actual"), 320, -406, 122, function() ns.addCurrentZone(); refresh() end)
button(L("Remove current zone", "Quitar zona actual"), 448, -406, 128, function() ns.removeCurrentZone(); refresh() end)
local extraLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
extraLabel:SetPoint("TOPLEFT", 320, -436)
extraLabel:SetWidth(256); extraLabel:SetJustifyH("LEFT")
button(L("Print debug report", "Imprimir informe de error"), 320, -492, 180, function() ns.printDebug() end)

-- Adaptive Graphics: optional situation profiles (open world, city, dungeon, raid, PvP).
-- Off by default; capital mode above stays in charge until this is ticked.
header(L("Adaptive graphics (optional)", "Gráficos adaptativos (opcional)"), -566)
check(L("Use situation profiles instead of capital mode", "Usar perfiles por situación en vez del modo capital"), 16, -592,
    function() return db().adaptive ~= nil and db().adaptive.enabled == true end,
    function(v) ns.setAdaptiveEnabled(v) end)
button(L("Open Adaptive Graphics window", "Abrir ventana de Gráficos Adaptativos"), 400, -588, 180, function()
    local FT = ns.FT
    if FT and FT.UI and FT.UI.Toggle then FT.UI.Toggle() end
end)
button(L("Open setup wizard", "Abrir asistente de configuración"), 400, -618, 180, function()
    local FT = ns.FT
    if FT and FT.UI and FT.UI.ShowWizard then FT.UI.ShowWizard() end
end)

local status = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
status:SetPoint("TOPLEFT", 16, -656)
status:SetWidth(560); status:SetJustifyH("LEFT")
local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
hint:SetPoint("TOPLEFT", 16, -680)
hint:SetWidth(560); hint:SetJustifyH("LEFT")
hint:SetText(L("Keybinds: Game Menu > Options > Key Bindings > WildCity. All settings are also on this panel. Slash commands still work: /wildcity help.",
    "Teclas: Menú del juego > Opciones > Asignación de teclas > WildCity. Todos los ajustes también están en este panel. Los comandos siguen funcionando: /wildcity help."))

refresh = function()
    for _, c in ipairs(controls) do c.refresh() end
    local d = db()
    local cur = (GetZoneText and GetZoneText()) or L("unknown", "desconocida")
    zoneLabel:SetText(L("Current zone: ", "Zona actual: ") .. cur)
    local names = {}
    for _, z in ipairs(d.extraZones) do
        names[#names + 1] = tostring(z.name or (z.id and (L("Map ", "Mapa ") .. tostring(z.id))) or "?")
    end
    extraLabel:SetText(L("Added zones: ", "Zonas añadidas: ") .. (#names > 0 and table.concat(names, ", ") or L("none", "ninguna")))
    local text = ns.statusText()
    if ns.conflictAddon then
        status:SetText("|cffff5555" .. text .. "|r")
    elseif ns.preview then
        status:SetText("|cffffff00" .. text .. "|r")
    elseif ns.active or (d.adaptive and d.adaptive.enabled) then
        status:SetText("|cff66ff66" .. text .. "|r")
    else
        status:SetText(text)
    end
end
ns.panelRefresh = refresh
panel:SetScript("OnShow", refresh)

-- register in the options window: new Settings API when present, old Interface Options otherwise
local category
if Settings and Settings.RegisterCanvasLayoutCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, "WildCity")
    Settings.RegisterAddOnCategory(category)
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
end

function ns.openOptions()
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel); InterfaceOptionsFrame_OpenToCategory(panel)
    end
end
