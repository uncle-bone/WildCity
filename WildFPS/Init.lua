local _, ns = ...
local L = ns.L

local Detector = ns.Detector
local Overlay  = ns.Overlay
local Launcher = ns.Launcher
local DB       = ns.DB

local combatStart = 0

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("ZONE_CHANGED")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ns.ADDON then
            DB:Init()
            if ns.Settings then ns.Settings:Invalidate() end
        elseif DB.data then
            -- A load-on-demand addon appeared after we started; refresh the list
            -- so it can be attributed.
            Detector:RebuildAddonList()
        end

    elseif event == "PLAYER_LOGIN" then
        Overlay:Create()
        Launcher:Update()
        Detector:RebuildAddonList()
        if ns.Listeners then ns.Listeners:Install() end
        if DB.settings.monitoring == false then
            Detector:Disable()
        else
            if ns.Tracking then ns.Tracking:StartSession("login") end
            Detector:Enable()
        end

    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Loading screens spike for reasons that aren't anyone's addon.
        Detector:StartGrace()
        Detector:RebuildAddonList()
        if ns.Tracking then ns.Tracking:NoteZone() end

        -- Memory costs about 50 ms to read, so it is sampled only here, inside
        -- the grace window just started. See DESIGN-NOTES.md: Memory sampling.
        if DB.settings.monitoring ~= false then
            Detector:SampleAddonMemory()
        end

    elseif event == "PLAYER_LOGOUT" then
        if ns.Tracking then ns.Tracking:FinishSession("logout") end

    elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_NEW_AREA" then
        if ns.Tracking then ns.Tracking:NoteZone() end

    elseif event == "PLAYER_REGEN_DISABLED" then
        combatStart = time()
        DB:BeginPull()
        Overlay:SetCombat(true)

    elseif event == "PLAYER_REGEN_ENABLED" then
        Overlay:SetCombat(false)
        Overlay:ShowPullSummary(combatStart)
    end
end)

-- ---------------------------------------------------------------------------
-- Slash commands
-- ---------------------------------------------------------------------------
-- /sa opens the report, /sa reset brings a lost button back, /sa off removes
-- the detector's OnUpdate and event registrations (cheap off switch), /sa on
-- resumes monitoring. Every setting lives in the right-click menu.
local function setMonitoring(on)
    local s = DB.settings
    if on then
        if s.monitoring ~= false then
            ns.Print(L.MONITOR_ON)
            return
        end
        s.monitoring = true
        Detector:RebuildAddonList()
        if ns.Tracking then ns.Tracking:StartSession("monitoring on") end
        Detector:Enable()
        ns.Print(L.MONITOR_ON)
    else
        if s.monitoring == false then
            ns.Print(L.MONITOR_OFF)
            return
        end
        s.monitoring = false
        if ns.Tracking then ns.Tracking:FinishSession("monitoring off") end
        Detector:Disable()
        if Overlay.ClearToasts then Overlay:ClearToasts() end
        ns.Print(L.MONITOR_OFF)
    end
end

local function handleSlash(input)
    local cmd = (input or ""):lower():match("^%s*(%S*)")
    if cmd == "reset" then
        Overlay:ResetPosition()
        Overlay:ResetExportPosition()
        ns.Print(L.SLASH_RESET)
    elseif cmd == "off" then
        setMonitoring(false)
    elseif cmd == "on" then
        setMonitoring(true)
    else
        Overlay:ShowExport()
    end
end

SLASH_STUTTERALERT1 = "/sa"
SLASH_STUTTERALERT2 = "/stutteralert"
SlashCmdList["STUTTERALERT"] = handleSlash
