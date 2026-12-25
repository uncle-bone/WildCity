-- Minimal WoW client mock for WildCity tests (Lua 5.1, no game client needed).
local M = {}

local DEFAULT_CVARS = {
    graphicsQuality = "5",
    graphicsViewDistance = "7",
    graphicsEnvironmentDetail = "6",
    graphicsGroundClutter = "5",
    graphicsParticleDensity = "4",
    farclip = "9000",
    nameplateShowFriendlyPlayers = "1",
    nameplateShowFriends = "1",
    nameplateShowFriendlyNPCs = "1",
    nameplateShowFriendlyNpcs = "1",
    graphicsShadowQuality = "3",
    graphicsSpellDensity = "4",
    -- Hidden CVars rewritten by the game's preset sliders, as ForeverVisuals custom values.
    groundEffectDensity = "128",
    groundEffectDist = "200",
    groundEffectFade = "180",
    weatherDensity = "2",
    lodObjectCullSize = "14",
    lodObjectFadeScale = "150",
    -- The rest of the graphics CVars used by Adaptive Graphics.
    graphicsTextureResolution = "2",
    graphicsLiquidDetail = "2",
    graphicsPBRLiquidDetail = "1",
    graphicsSSAO = "2",
    graphicsDepthEffects = "2",
    graphicsComputeEffects = "2",
    graphicsLightMode = "2",
    graphicsProjectedTextures = "1",
    terrainLodDist = "700",
    doodadLodScale = "120",
    ResampleAlwaysSharpen = "1",
    ffxAntiAliasingMode = "3",
    textureFilteringMode = "4",
    RenderScale = "1",
    useTargetFPS = "0",
    useMaxFPS = "0",
    maxFPS = "120",
    vsync = "0",
}

local function newWidget(kind, env, name, parent, template)
    local w = {
        kind = kind,
        name = name,
        parent = parent,
        template = template,
        scripts = {},
        registered = {},
    }
    function w:SetPoint() end
    function w:SetWidth() end
    function w:SetHeight() end
    function w:SetSize() end
    function w:SetJustifyH() end
    function w:SetJustifyV() end
    function w:SetText(text) self.text = text end
    function w:GetText() return self.text end
    function w:GetName() return self.name end
    function w:SetMovable() end
    function w:EnableMouse() end
    function w:RegisterForDrag() end
    function w:RegisterForClicks() end
    function w:SetFrameStrata() end
    function w:SetFrameLevel() end
    function w:SetToplevel() end
    function w:SetClampedToScreen() end
    function w:SetAlpha(a) self.alpha = a end
    function w:IsShown() return self.shown == true end
    function w:SetOrientation() end
    function w:SetBackdrop() end
    function w:SetBackdropColor() end
    function w:SetBackdropBorderColor() end
    function w:SetTexture() end
    function w:SetColorTexture() end
    function w:SetHighlightTexture() end
    function w:SetThumbTexture() end
    function w:SetSpacing() end
    function w:SetWordWrap() end
    function w:SetTextColor() end
    function w:ClearAllPoints() end
    function w:SetAutoFocus() end
    function w:SetNumeric() end
    function w:SetMaxLetters() end
    function w:StartMoving() end
    function w:StopMovingOrSizing() end
    function w:SetScrollChild(child) self.scrollChild = child end
    function w:EnableMouseWheel() end
    function w:SetVerticalScroll(v) self.vscroll = v end
    function w:GetVerticalScroll() return self.vscroll or 0 end
    function w:GetVerticalScrollRange() return 0 end
    function w:CreateTexture(tname, layer, ttemplate)
        return newWidget("Texture", env, tname, self, ttemplate)
    end
    function w:GetFontString()
        if not self._font then self._font = newWidget("FontString", env, nil, self) end
        return self._font
    end
    function w:RegisterEvent(event) self.registered[event] = true end
    function w:UnregisterEvent(event) self.registered[event] = nil end
    function w:SetScript(event, fn) self.scripts[event] = fn end
    function w:GetScript(event) return self.scripts[event] end
    function w:Show()
        self.shown = true
        if self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function w:Hide() self.shown = false end
    function w:CreateFontString(fsName, layer, fsTemplate)
        local fs = newWidget("FontString", env, fsName, self, fsTemplate)
        fs.text = ""
        return fs
    end
    if kind == "CheckButton" or kind == "Button" then
        function w:SetChecked(v) self.checked = v and true or false end
        function w:GetChecked() return self.checked end
        function w:Enable() self.disabled = false end
        function w:Disable() self.disabled = true end
        function w:Click(checked)
            if self.disabled then return end
            if self.kind == "CheckButton" then
                if checked == nil then checked = not self.checked end
                self.checked = checked and true or false
            end
            if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton", false) end
        end
    end
    if kind == "Slider" then
        function w:SetMinMaxValues(minValue, maxValue) self.minValue, self.maxValue = minValue, maxValue end
        function w:SetValueStep(step) self.valueStep = step end
        function w:SetObeyStepOnDrag() end
        function w:SetValue(v)
            self.value = v
            if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v, false) end
        end
        function w:GetValue() return self.value end
        function w:SetUserValue(v)
            self.value = v
            if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v, true) end
        end
        if name then
            env[name .. "Low"] = newWidget("FontString", env, name .. "Low", self)
            env[name .. "High"] = newWidget("FontString", env, name .. "High", self)
            env[name .. "Text"] = newWidget("FontString", env, name .. "Text", self)
        end
    end
    table.insert(env._mock.frames, w)
    if name then env[name] = w end
    return w
end

function M.new(opts)
    opts = opts or {}
    local mock = {
        prints = {},
        frames = {},
        timers = {},
        timerDelays = {},
        setCvars = {},
        fps = opts.fps or 60,
        inCombat = false,
        locale = opts.locale or "enUS",
        map = opts.map or 1429,
        zone = opts.zone == nil and "Elwynn Forest" or opts.zone,
        subzone = opts.subzone,
        autoTimers = opts.autoTimers ~= false,
        engineSideEffects = opts.engineSideEffects ~= false,
        presetRewrite = opts.presetRewrite == true,
        addons = opts.addons or { { name = "WildCity", title = "WildCity", loaded = true } },
        openedCategory = nil,
        categoryFrame = nil,
        categoryId = nil,
    }
    if opts.map == nil and opts.zone == nil then mock.map = 1429; mock.zone = "Elwynn Forest" end
    if opts.locationOutside == true then mock.map = 1429; mock.zone = "Elwynn Forest" end

    local cvars = {}
    for k, v in pairs(DEFAULT_CVARS) do cvars[k] = v end
    if opts.cvars then for k, v in pairs(opts.cvars) do cvars[k] = v end end
    mock.cvars = cvars

    local env = setmetatable({}, { __index = _G })
    env._G = env
    env._mock = mock

    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
        mock.prints[#mock.prints + 1] = table.concat(parts, " ")
    end
    env.GetLocale = function() return mock.locale end
    env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    env.InCombatLockdown = function() return mock.inCombat end
    env.GetCVar = function(name) return mock.cvars[name] end
    env.SetCVar = function(name, value)
        mock.cvars[name] = tostring(value)
        mock.setCvars[#mock.setCvars + 1] = { name = name, value = tostring(value) }
        -- Optional test: the base preset rewrites other graphics sliders when it changes.
        if mock.presetRewrite and name == "graphicsQuality" then
            mock.cvars.graphicsParticleDensity = "0"
            mock.cvars.graphicsViewDistance = "1"
        end
        -- Mimic the engine: the preset sliders rewrite linked grass/weather/object CVars.
        if mock.engineSideEffects ~= false then
            if name == "graphicsGroundClutter" then
                mock.cvars.groundEffectDensity = "16"
                mock.cvars.groundEffectDist = "70"
                mock.cvars.groundEffectFade = "60"
            elseif name == "graphicsParticleDensity" then
                mock.cvars.weatherDensity = "1"
            elseif name == "graphicsViewDistance" or name == "graphicsEnvironmentDetail" then
                mock.cvars.lodObjectCullSize = "19"
                mock.cvars.lodObjectFadeScale = "90"
            end
        end
        return true
    end
    env.GetFPS = function() return mock.fps end
    env.GetFramerate = function() return mock.fps end
    env.IsInInstance = function()
        return mock.inInstance == true, mock.instanceType
    end
    env.GetZoneText = function() return mock.zone end
    env.GetSubZoneText = function() return mock.subzone end
    env.C_Map = {
        GetBestMapForUnit = function(unit)
            if unit == "player" then return mock.map end
            return nil
        end,
    }
    env.C_Timer = {
        After = function(delay, fn)
            mock.timerDelays[#mock.timerDelays + 1] = delay
            if mock.autoTimers then fn() else mock.timers[#mock.timers + 1] = fn end
        end,
    }
    env.CreateFrame = function(kind, name, parent, template)
        return newWidget(kind, env, name, parent, template)
    end
    env.SlashCmdList = {}
    env.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name)
            mock.categoryFrame = frame
            mock.categoryId = (mock.categoryId or 0) + 1
            local id = mock.categoryId
            return {
                GetID = function() return id end,
                frame = frame,
                name = name,
            }
        end,
        RegisterAddOnCategory = function(category) mock.addonCategory = category end,
        OpenToCategory = function(id) mock.openedCategory = id end,
    }
    env.C_AddOns = {
        GetNumAddOns = function() return #mock.addons end,
        GetAddOnInfo = function(index)
            local a = mock.addons[index]
            if a then return a.name, a.title or a.name end
            return nil
        end,
        IsAddOnLoaded = function(indexOrName)
            if type(indexOrName) == "number" then
                local a = mock.addons[indexOrName]
                return a ~= nil and a.loaded == true
            end
            for _, a in ipairs(mock.addons) do
                if a.name == indexOrName then return a.loaded == true end
            end
            return false
        end,
        GetAddOnMetadata = function(name, field)
            if field == "Version" then return opts.version or "1.2.3" end
            return nil
        end,
    }

    if opts.spy ~= false then
        local spy = {
            db = { profile = { Enabled = opts.spyEnabled ~= false } },
            calls = {},
        }
        function spy:EnableSpy(enable, changeDisplay, hideMessage)
            self.calls[#self.calls + 1] = {
                enable = enable and true or false,
                changeDisplay = changeDisplay,
                hideMessage = hideMessage,
            }
            self.db.profile.Enabled = enable and true or false
        end
        env.Spy = spy
        mock.spy = spy
    else
        env.Spy = nil
        mock.spy = nil
    end

    env.WildCityDB = opts.wildCityDB
    env.CityModeDB = opts.cityModeDB
    env.ModoCiudadDB = opts.modoCiudadDB
    env.ForeverVisualsDB = opts.foreverVisualsDB
    env.WFAdaptiveGraphicsDB = opts.wfAdaptiveGraphicsDB

    function mock:Load(root)
        root = root or "."
        local ns = {}
        self.ns = ns
        local files = {
            root .. "/WildCity/Data/ExternalScan.lua",
            root .. "/WildCity/Data/GpuLog.lua",
            root .. "/WildCity/WildCity.lua",
            root .. "/WildCity/AdaptiveCore.lua",
            root .. "/WildCity/AdaptiveMode.lua",
            root .. "/WildCity/AdaptiveUI.lua",
            root .. "/WildCity/Options.lua",
        }
        for _, path in ipairs(files) do
            local chunk, err = loadfile(path)
            assert(chunk, "compile " .. path .. ": " .. tostring(err))
            setfenv(chunk, env)
            chunk("WildCity", ns)
        end
        return ns
    end

    function mock:Fire(event, ...)
        local args = { ... }
        for _, w in ipairs(self.frames) do
            if w.registered and w.registered[event] and w.scripts.OnEvent then
                w.scripts.OnEvent(w, event, unpack(args))
            end
        end
    end

    function mock:FlushTimers()
        while #self.timers > 0 do
            local fn = table.remove(self.timers, 1)
            fn()
        end
    end

    function mock:Chat()
        return table.concat(self.prints, "\n")
    end

    function mock:LastPrint()
        return self.prints[#self.prints] or ""
    end

    function mock:FindCheckbox(label)
        for _, w in ipairs(self.frames) do
            if w.kind == "CheckButton" and w.labelText == label then return w end
        end
        return nil
    end

    function mock:FindButton(label)
        for _, w in ipairs(self.frames) do
            if w.kind == "Button" and (w.labelText == label or w.text == label) then return w end
        end
        return nil
    end

    function mock:FindSlider(prefix)
        for _, w in ipairs(self.frames) do
            if w.kind == "Slider" and w.name then
                local title = env[w.name .. "Text"]
                if title and type(title.text) == "string" and title.text:find(prefix, 1, true) == 1 then
                    return w
                end
            end
        end
        return nil
    end

    return mock, env
end

return M
