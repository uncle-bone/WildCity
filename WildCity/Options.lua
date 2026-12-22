-- WildCity options panel (Game Menu > Options > AddOns > WildCity, or /wildcity)
local ADDON, ns = ...
local L = ns.L

local panel = CreateFrame("Frame")
panel.name = "WildCity"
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
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    cb.refresh = function() cb:SetChecked(get()) end
    table.insert(controls, cb)
    return cb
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
sub:SetText(L("In capital cities, lowers what weighs on WoW's main CPU core and restores your settings when you leave. Changes apply at once if you are in a capital.",
    "En las capitales baja lo que carga el núcleo principal de WoW y al salir restaura tus ajustes. Los cambios se aplican al momento si estás en una capital."))

local db = ns.db
check(L("Enabled", "Activado"), 16, -62, function() return db().enabled end, function(v) db().enabled = v; ns.update() end)
check(L("Pause Spy in capitals", "Pausar Spy en las capitales"), 16, -88, function() return db().pauseSpy end, function(v) db().pauseSpy = v; ns.update(true) end)
check(L("Chat messages", "Avisos en el chat"), 16, -114, function() return db().chat end, function(v) db().chat = v end)

header(L("City values", "Valores en ciudad"), -152)
slider(L("View distance", "Distancia de visión"), 24, -184, 1, 10, 1, "graphicsViewDistance")
slider(L("Environment detail", "Detalle de entorno"), 24, -232, 1, 10, 1, "graphicsEnvironmentDetail")
slider(L("Ground clutter", "Vegetación"), 24, -280, 1, 10, 1, "graphicsGroundClutter")
slider(L("Particle density", "Partículas"), 24, -328, 1, 5, 1, "graphicsParticleDensity")
slider(L("Draw distance (farclip)", "Distancia de dibujado (farclip)"), 24, -376, 1000, 7000, 500, "farclip")

header(L("Capitals", "Capitales"), -152, 320)
for i, c in ipairs(ns.CAPITALS) do
    check(c.name, 320, -170 - (i - 1) * 26, function() return db().capitals[c.id] end, function(v) db().capitals[c.id] = v; ns.update() end)
end

local status = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
status:SetPoint("TOPLEFT", 16, -430)
local function refresh()
    for _, c in ipairs(controls) do c.refresh() end
    status:SetText(ns.active and L("|cff66ff66Now in city mode.|r", "|cff66ff66Ahora en modo ciudad.|r") or L("Now using your normal settings.", "Ahora con tus ajustes normales."))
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
