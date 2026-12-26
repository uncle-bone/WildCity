-- Offline checks for the WildFPS package. Runs with Lua 5.1.
-- Checks the TOC, file list, naming, unified monitor and required features.
-- Live in-game behavior must still be checked in the game (see TESTING.md).

local function read(path)
    local f, err = io.open(path, "rb")
    if not f then return nil, err end
    local s = f:read("*a")
    f:close()
    return s
end

local function exists(path)
    local f = io.open(path, "rb")
    if f then f:close(); return true end
    return false
end

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL: " .. name .. (detail and (" (" .. tostring(detail) .. ")") or ""))
    end
end

local function has(path, needle)
    local text = read(path)
    return text ~= nil and text:find(needle, 1, true) ~= nil
end

local function anyFileContains(files, needle, skip)
    local found = {}
    for _, path in ipairs(files) do
        if not (skip and skip[path]) and has(path, needle) then found[#found + 1] = path end
    end
    return found
end

local tocListed = {}
local function listFiles()
    local files = {}
    local ok, pipe = pcall(io.popen, 'find WildFPS -type f 2>/dev/null')
    if ok and pipe then
        for line in pipe:lines() do files[#files + 1] = line end
        pipe:close()
    end
    if #files == 0 then
        for _, line in ipairs(tocListed) do
            local rel = line:gsub("\\", "/")
            if rel:lower():sub(-4) == ".lua" then files[#files + 1] = "WildFPS/" .. rel end
        end
        for _, extra in ipairs({ "WildFPS/WildFPS.toc", "WildFPS/LICENSE", "WildFPS/Panel/Templates.xml", "WildFPS/Media/logo.tga", "WildFPS/Media/glow.tga", "WildFPS/Media/portrait.tga" }) do
            files[#files + 1] = extra
        end
    end
    return files
end

local toc = (assert(read("WildFPS/WildFPS.toc"), "WildFPS/WildFPS.toc is missing"):gsub("\r", ""))

-- TOC metadata
local version = (toc:match("## Version:%s*([^\n]+)") or ""):gsub("%s+$", "")
check("TOC version is 3.0.3", version == "3.0.3", version)
local interface = toc:match("## Interface:%s*([^\n]+)") or ""
check("TOC supports interface 16001", interface:find("16001", 1, true) ~= nil, interface)
check("TOC supports interface 16002", interface:find("16002", 1, true) ~= nil, interface)
check("TOC title is WildFPS", (toc:match("## Title:%s*([^\n]+)") or ""):find("WildFPS", 1, true) ~= nil)
check("TOC author is uncle-bone", (toc:match("## Author:%s*([^\n]+)") or ""):gsub("%s+$", "") == "uncle-bone")
check("TOC points at our repository", (toc:match("## X%-Website:%s*([^\n]+)") or ""):gsub("%s+$", "") == "https://github.com/uncle-bone/WildFPS")
check("TOC has no old Curse id", not toc:find("X-Curse", 1, true))
local saved = toc:match("## SavedVariables:%s*([^\n]+)") or ""
check("TOC declares WildFPSDB", saved:find("WildFPSDB", 1, true) ~= nil, saved)
check("TOC declares legacy ForeverSmartGraphicsDB for one-time copy", saved:find("ForeverSmartGraphicsDB", 1, true) ~= nil, saved)
check("TOC declares legacy StutterAlertDB for one-time copy", saved:find("StutterAlertDB", 1, true) ~= nil, saved)
check("TOC has no old WildFPSStutterDB", not saved:find("WildFPSStutterDB", 1, true), saved)
check("TOC icon is in our Media folder", (toc:match("## IconTexture:%s*([^\n]+)") or ""):gsub("%s+$", "") == "Interface\\AddOns\\WildFPS\\Media\\logo")
check("TOC uses our compartment functions", toc:find("AddonCompartmentFunc: WildFPS_OnCompartmentClick", 1, true) ~= nil)

-- Load order and files
local listed = {}
for line in toc:gmatch("[^\n]+") do
    local trimmed = line:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed ~= "" and not trimmed:find("^#") and not trimmed:find("^##") then
        listed[#listed + 1] = trimmed
        tocListed[#tocListed + 1] = trimmed
    end
end
local missing = {}
for _, rel in ipairs(listed) do
    local path = "WildFPS/" .. rel:gsub("\\", "/")
    if not exists(path) then missing[#missing + 1] = path end
end
check("Every TOC file exists", #missing == 0, table.concat(missing, ", "))

local function listedFile(rel)
    for _, item in ipairs(listed) do
        if item == rel then return true end
    end
    return false
end
for _, rel in ipairs({ "Core.lua", "NewsData.lua", "Location.lua", "Monitor/Detector.lua", "Monitor/Tracking.lua", "Monitor/Database.lua", "Monitor/Report.lua", "Monitor/Monitor.lua", "Panel/MonitorTab.lua", "Panel/Panel.lua", "Panel/GeneralTab.lua" }) do
    check("TOC loads " .. rel, listedFile(rel))
end
for _, rel in ipairs({ "Overlay.lua", "Launcher.lua", "Init.lua", "Adaptive.lua", "Flavor.lua", "Monitor/Overlay.lua", "Monitor/Launcher.lua", "Monitor/Init.lua" }) do
    check("TOC does not load old " .. rel, not listedFile(rel))
end
check("Old overlay file is gone", not exists("WildFPS/Overlay.lua"))
check("Old launcher file is gone", not exists("WildFPS/Launcher.lua"))
check("Old adaptive file is gone", not exists("WildFPS/Adaptive.lua"))
check("Old Libs folder is gone", not exists("WildFPS/Libs"))
check("Old Locales folder is gone", not exists("WildFPS/Locales"))

-- Rename checks
local core = read("WildFPS/Core.lua") or ""
check("Core exports WildFPS global", core:find("^WildFPS = ns", 1) ~= false or core:find("WildFPS = ns", 1, true) ~= nil)
check("Core chat prefix is WildFPS", core:find("WildFPS|r", 1, true) ~= nil)
check("Core slash opens /wildfps", core:find('"/wildfps"', 1, true) ~= nil)
check("Core keeps /wfps alias", core:find('"/wfps"', 1, true) ~= nil)
check("Core keeps /wf alias", core:find('"/wf"', 1, true) ~= nil)
check("Core keeps /fsg alias", core:find('"/fsg"', 1, true) ~= nil)
check("Core no longer has the old slash global", not core:find("FOREVERSMARTGRAPHICS", 1, true))
check("Core mentions the monitor command in help", core:find("monitor on|off", 1, true) ~= nil)
check("Core migrates old ForeverSmartGraphicsDB", core:find('rawget(_G, "ForeverSmartGraphicsDB")', 1, true) ~= nil)
check("Core ignores old string-version WildFPSDB", core:find('type(stored.version) == "string"', 1, true) ~= nil)
check("Core no longer has the alert icon option", not core:find("monitorIcon", 1, true))
check("Core defaults monitor alerts on", core:find("options.monitorAlerts = bool(options.monitorAlerts, true)", 1, true) ~= nil)
check("Core stores saved minimap FPS position", core:find("options.fpsPos", 1, true) ~= nil)

local files = listFiles()
local luaFiles = {}
for _, path in ipairs(files) do
    if path:lower():sub(-4) == ".lua" then luaFiles[#luaFiles + 1] = path end
end
check("File scan found the addon", #luaFiles > 25, #luaFiles)
local oldPaths = {}
for _, path in ipairs(luaFiles) do
    if has(path, "AddOns\\ForeverSmartGraphics") or has(path, "AddOns\\\\ForeverSmartGraphics") then oldPaths[#oldPaths + 1] = path end
end
check("No media path points at ForeverSmartGraphics", #oldPaths == 0, table.concat(oldPaths, ", "))
local oldGlobals = anyFileContains(luaFiles, "ForeverSmartGraphics_")
check("No old ForeverSmartGraphics global names remain", #oldGlobals == 0, table.concat(oldGlobals, ", "))
local oldFrames = anyFileContains(luaFiles, "ForeverSmartGraphicsMinimap")
check("No old ForeverSmartGraphics frame names remain", #oldFrames == 0, table.concat(oldFrames, ", "))
local adaptive = anyFileContains(luaFiles, "WoW Forever Adaptive Graphics")
check("No WoW Forever Adaptive Graphics text remains in code", #adaptive == 0, table.concat(adaptive, ", "))
local stutterDb = anyFileContains(luaFiles, "WildFPSStutterDB")
check("No separate WildFPSStutterDB table remains", #stutterDb == 0, table.concat(stutterDb, ", "))
local overlay = anyFileContains(luaFiles, "ns.Overlay")
check("No old Overlay calls remain", #overlay == 0, table.concat(overlay, ", "))
local libdb = anyFileContains(luaFiles, "LibDBIcon", { ["WildFPS/Monitor/Constants.lua"] = true })
check("No LibDBIcon library or launcher remains", #libdb == 0, table.concat(libdb, ", "))
check("No LibDBIcon files are packaged", not exists("WildFPS/Libs/LibDBIcon-1.0") and not exists("WildFPS/LibDBIcon-1.0"))
local oldSlash = anyFileContains(luaFiles, "SlashCmdList[\"STUTTERALERT\"]")
check("Old StutterAlert slash handler is gone", #oldSlash == 0, table.concat(oldSlash, ", "))

-- StutterAlert name allowed only in one-time migration, license and docs, not as a second addon UI
local stutterMentions = anyFileContains(luaFiles, "StutterAlert")
local allowedStutter = { ["WildFPS/Monitor/Database.lua"] = true, ["WildFPS/NewsData.lua"] = true }
local badStutter = {}
for _, path in ipairs(stutterMentions) do
    if not allowedStutter[path] then badStutter[#badStutter + 1] = path end
end
check("StutterAlert name only remains in one-time history copy", #badStutter == 0, table.concat(badStutter, ", "))

-- Unity: one engine inside one addon
check("Database keeps stutter data inside WildFPSDB", has("WildFPS/Monitor/Database.lua", "ns.db.stutter"))
check("Database copies old StutterAlertDB once", has("WildFPS/Monitor/Database.lua", 'rawget(_G, "StutterAlertDB")'))
check("Detector reports to ns.Monitor", has("WildFPS/Monitor/Detector.lua", "ns.Monitor:PushToast"))
check("Detector uses ns.Monitor for state", has("WildFPS/Monitor/Detector.lua", "ns.Monitor:Refresh(state)"))
check("Detector uses ns.Monitor for throttle", has("WildFPS/Monitor/Detector.lua", "ns.Monitor:SetThrottled"))
check("Monitor module defines ns.Monitor", has("WildFPS/Monitor/Monitor.lua", "ns.Monitor = Monitor"))
check("Monitor module no longer has the alert icon frame", not has("WildFPS/Monitor/Monitor.lua", '"WildFPSAlertIcon"') and not has("WildFPS/Monitor/Monitor.lua", "function Monitor:UpdateIcon"))
check("Monitor adds severity, recent hitches and top sources to the minimap tooltip", has("WildFPS/Monitor/Monitor.lua", "function Monitor:AppendTipLines") and has("WildFPS/Monitor/Monitor.lua", "M.TT_SEVERITY") and has("WildFPS/Monitor/Monitor.lua", "M.TT_RECENT_HEADER") and has("WildFPS/Monitor/Monitor.lua", "M.TT_TOP_HEADER"))
check("Monitor tooltip lines do not repeat FPS or latency", not has("WildFPS/Monitor/Monitor.lua", "Now: %d fps.") and not has("WildFPS/Monitor/Monitor.lua", "Latency: %d ms."))
check("Monitor cause names use the monitor locale", has("WildFPS/Monitor/Monitor.lua", 'M[r.causeKey or "HEADLINE_ENGINE"]') and not has("WildFPS/Monitor/Monitor.lua", "L[r.causeKey"))
check("Performance page cause names use the monitor locale", has("WildFPS/Panel/MonitorTab.lua", 'M[r.causeKey or "HEADLINE_ENGINE"]') and not has("WildFPS/Panel/MonitorTab.lua", "L[r.causeKey"))
check("Alert pop-ups anchor to the minimap FPS readout when shown", has("WildFPS/Monitor/Monitor.lua", "UI.MinimapFpsFrame") and has("WildFPS/Panel/Panel.lua", "function UI.MinimapFpsFrame()"))
check("Monitor pushes live alerts", has("WildFPS/Monitor/Monitor.lua", "function Monitor:PushToast"))
check("Monitor pushes error alerts", has("WildFPS/Monitor/Monitor.lua", "function Monitor:PushErrorToast"))
check("Monitor handles pull summaries", has("WildFPS/Monitor/Monitor.lua", "function Monitor:ShowPullSummary"))
check("Monitor has on/off switch", has("WildFPS/Monitor/Monitor.lua", "function Monitor:SetMonitoring"))
check("Monitor reset positions clears the saved FPS position", has("WildFPS/Monitor/Monitor.lua", "ns.db.options.fpsPos = nil") and not has("WildFPS/Monitor/Monitor.lua", "monitorIconPos"))
check("Monitor command is registered", has("WildFPS/Monitor/Monitor.lua", "function ns.commands.monitor"))
check("Monitor wires login and zone events", has("WildFPS/Monitor/Monitor.lua", 'ns.On("PLAYER_LOGIN"') and has("WildFPS/Monitor/Monitor.lua", 'ns.On("PLAYER_ENTERING_WORLD"'))
check("Monitor writes sessions", has("WildFPS/Monitor/Monitor.lua", 'Tracking:StartSession("login")'))
check("Monitor report module exists", has("WildFPS/Monitor/Report.lua", "function Report.Text()"))
check("Monitor report includes totals, sources, errors and advice", has("WildFPS/Monitor/Report.lua", "Top stutter sources") and has("WildFPS/Monitor/Report.lua", "Lua errors") and has("WildFPS/Monitor/Report.lua", "Advice"))
local locale = read("WildFPS/Monitor/enUS.lua") or ""
check("Monitor locale addon title is WildFPS", locale:find('L.ADDON_TITLE                  = "WildFPS"', 1, true) ~= nil or locale:find('L.ADDON_TITLE = "WildFPS"', 1, true) ~= nil)
check("Monitor off text no longer points at /sa", not locale:find("Type /sa on", 1, true))

-- Performance page
check("Performance page is registered", has("WildFPS/Panel/MonitorTab.lua", 'UI.AddPage({ key = "monitor", order = 4'))
check("Performance title is defined", has("WildFPS/Panel/Shared.lua", 'TAB_MONITOR = "Performance"'))
check("Panel lists Performance under Addon", has("WildFPS/Panel/Panel.lua", 'pages = { "monitor", "general" }'))
check("Panel page order includes Performance", has("WildFPS/Panel/Panel.lua", '"smart", "monitor", "general"'))
check("Panel maps report/stutter keys to Performance", has("WildFPS/Panel/Panel.lua", 'stutter = "monitor"') and has("WildFPS/Panel/Panel.lua", 'report = "monitor"'))
check("Options page comes after Performance", has("WildFPS/Panel/GeneralTab.lua", 'key = "general", order = 5'))
local tab = read("WildFPS/Panel/MonitorTab.lua") or ""
check("Performance page has monitor toggle", tab:find("Monitor for stutters", 1, true) ~= nil)
check("Performance page has no alert icon toggle", not tab:find("Show alert icon", 1, true))
check("Performance page has alert pop-up toggle", tab:find("Show stutter alert pop-ups", 1, true) ~= nil)
check("Performance page has copy report button", tab:find('COPY = "Copy report"', 1, true) ~= nil)
check("Performance page has reset FPS position button", tab:find('RESET = "Reset FPS position"', 1, true) ~= nil)
check("Performance page has clear history button", tab:find('CLEAR = "Clear history"', 1, true) ~= nil)
check("Performance page shows status, sources, recent, errors and advice", tab:find("statusText", 1, true) ~= nil and tab:find("sourcesText", 1, true) ~= nil and tab:find("recentText", 1, true) ~= nil and tab:find("errorsText", 1, true) ~= nil and tab:find("adviceText", 1, true) ~= nil)
check("Performance page reads the monitor report", tab:find("ns.Report.Text()", 1, true) ~= nil)
check("Performance page has a live tick", tab:find("tick = tickPage", 1, true) ~= nil)
check("Performance page copy box supports Ctrl+C", tab:find("HighlightText()", 1, true) ~= nil and tab:find("EditBox", 1, true) ~= nil)

-- Minimap FPS + latency, movable, click opens Performance
local panel = read("WildFPS/Panel/Panel.lua") or ""
check("Minimap FPS shows latency", panel:find("FPS_LATENCY", 1, true) ~= nil)
check("Minimap FPS reads world latency", panel:find("GetNetStats", 1, true) ~= nil)
check("Minimap FPS is a movable button", panel:find('frame:RegisterForDrag("LeftButton")', 1, true) ~= nil and panel:find('frame:SetScript("OnDragStart", dragFps)', 1, true) ~= nil)
check("Minimap FPS drag saves its position", panel:find("ns.db.options.fpsPos = { x = x, y = y }", 1, true) ~= nil)
check("Minimap FPS uses the saved position", panel:find("local function fpsCustomPos()", 1, true) ~= nil)
check("Minimap FPS click opens Performance", panel:find('UI.OpenPanel("monitor")', 1, true) ~= nil)
check("Minimap FPS tooltip mentions drag", has("WildFPS/Panel/Shared.lua", "Drag: move it. Click: open the performance report."))
check("Minimap FPS format includes ms", has("WildFPS/Panel/Shared.lua", 'FPS_LATENCY = "%d fps  %d ms"'))
check("Minimap FPS colors FPS and latency on their own", panel:find("function UI.FpsHealthy", 1, true) ~= nil and panel:find("function UI.LatencyHealthy", 1, true) ~= nil and panel:find("function UI.FpsLatencyText", 1, true) ~= nil and panel:find("UI.FpsLatencyText(fps", 1, true) ~= nil)
check("Minimap FPS tooltip has colored FPS and latency lines", panel:find("L.FPS_TIP_NOW, fps", 1, true) ~= nil and panel:find("L.FPS_TIP_LATENCY, ms", 1, true) ~= nil)
check("Minimap FPS tooltip includes the monitor lines", panel:find("AppendTipLines(lines)", 1, true) ~= nil)
check("Minimap button still exists", panel:find('"WildFPSMinimapButton"', 1, true) ~= nil)
check("Minimap button click still toggles window", panel:find("ns.TogglePanel()", 1, true) ~= nil)
check("Compartment functions are WildFPS_", has("WildFPS/Panel/Panel.lua", "function WildFPS_OnCompartmentClick()"))

-- Location fix (Stormwind read as City)
local loc = read("WildFPS/Location.lua") or ""
check("Location has capital city zone names", loc:find("CAPITAL_ZONES", 1, true) ~= nil and loc:find('["stormwind city"] = true', 1, true) ~= nil)
check("Location checks zone name for cities", loc:find("zoneIsCity()", 1, true) ~= nil)
check("Location reads real zone text for city check", loc:find("GetRealZoneText", 1, true) ~= nil)
check("Location walks map parents for IsCityMap", loc:find("while id and not seen[id] do", 1, true) ~= nil)
check("Location uses zone name even when IsCityMap says false", loc:find("if city ~= true and zoneIsCity() then", 1, true) ~= nil)
check("Location hearth guess also knows capital names", loc:find("not isCapitalName(entry.name)", 1, true) ~= nil)

-- News, docs, license
local news = read("WildFPS/NewsData.lua") or ""
check("News has a 3.0.3 entry", news:find('version = "3.0.3"', 1, true) ~= nil)
check("News has a 3.0.2 entry", news:find('version = "3.0.2"', 1, true) ~= nil)
check("News 3.0.2 says the alert icon is gone", news:find("alert icon is gone", 1, true) ~= nil)
check("News has a 3.0.1 entry", news:find('version = "3.0.1"', 1, true) ~= nil)
check("News has a 3.0.0 entry", news:find('version = "3.0.0"', 1, true) ~= nil)
check("News 3.0.0 names Forever Smart Graphics", news:find("built on Forever Smart Graphics", 1, true) ~= nil)
check("News 3.0.0 names the Performance page", news:find("Performance page", 1, true) ~= nil)
check("News 3.0.0 names the alert icon", news:find("movable alert icon", 1, true) ~= nil)
check("News 3.0.0 names FPS and latency", news:find("latency", 1, true) ~= nil)
check("News 3.0.0 names the Stormwind fix", news:find("Stormwind City", 1, true) ~= nil and news:find("Open world", 1, true) ~= nil)
local license = read("WildFPS/LICENSE") or ""
check("License credits Forever Smart Graphics", license:find("Forever Smart Graphics", 1, true) ~= nil and license:find("HouseLegend", 1, true) ~= nil)
check("License credits StutterAlert", license:find("StutterAlert", 1, true) ~= nil)
check("License has uncle-bone copyright", license:find("Copyright (c) 2026 uncle-bone", 1, true) ~= nil)
local readme = read("README.md") or ""
check("README is for 3.0.3", readme:find("WildFPS 3.0.3", 1, true) ~= nil)
check("README names Forever Smart Graphics", readme:find("Forever Smart Graphics 1.1.1", 1, true) ~= nil)
check("README says StutterAlert is included as one addon", readme:find("as one addon", 1, true) ~= nil)
check("README does not describe old adaptive addon", not readme:find("WoW Forever Adaptive Graphics", 1, true))
check("README says there is no separate alert icon", readme:find("no separate alert icon", 1, true) ~= nil)
check("README names latency on the minimap", readme:find("FPS and world latency", 1, true) ~= nil)
check("TESTING has the Stormwind city check", has("TESTING.md", "Stormwind City"))
check("TESTING has the latency and drag check", has("TESTING.md", "world latency") and has("TESTING.md", "Left-click the readout without dragging"))
check("TESTING has the merged tooltip check", has("TESTING.md", "There is no separate alert icon") and has("TESTING.md", "Hover the minimap readout"))

-- Forbidden old contact info in addon code and TOC
local badAuthor = {}
for _, entry in ipairs(luaFiles) do
    local text = read(entry) or ""
    if text:find("racha", 1, true) or text:find("HouseLegend", 1, true) then badAuthor[#badAuthor + 1] = entry end
end
check("No old author contact in addon code", #badAuthor == 0, table.concat(badAuthor, ", "))
check("TOC has no old author", not toc:find("HouseLegend", 1, true) and not toc:find("racha", 1, true))
check("TOC version label matches 3.0.3 style", version == "3.0.3")

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
