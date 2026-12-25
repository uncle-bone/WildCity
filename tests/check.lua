-- Offline checks for the WildFPS package. Runs with Lua 5.1.
-- Checks the TOC, file list, version, naming and required features.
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

local toc = assert(read("WildFPS/WildFPS.toc"), "WildFPS/WildFPS.toc is missing")

local version = toc:match("## Version:%s*([^\r\n]+)")
check("TOC has a version", version ~= nil and version ~= "")
local interface = toc:match("## Interface:%s*([^\r\n]+)") or ""
check("TOC supports interface 16001", interface:find("16001", 1, true) ~= nil, interface)
check("TOC title is WildFPS", (toc:match("## Title:%s*([^\r\n]+)") or ""):find("WildFPS", 1, true) ~= nil)
check("TOC author is ours", (toc:match("## Author:%s*([^\r\n]+)") or "") == "uncle-bone")
check("TOC points at our repository", (toc:match("## X%-Website:%s*([^\r\n]+)") or "") == "https://github.com/uncle-bone/WildFPS")
local saved = toc:match("## SavedVariables:%s*([^\r\n]+)") or ""
check("TOC declares WildFPSDB", saved:find("WildFPSDB", 1, true) ~= nil, saved)
check("TOC declares WildFPSStutterDB", saved:find("WildFPSStutterDB", 1, true) ~= nil, saved)

local listed = 0
for line in toc:gmatch("[^\r\n]+") do
    if line ~= "" and not line:match("^##") and not line:match("^#") then
        listed = listed + 1
        local rel = line:gsub("\\", "/")
        check("TOC file exists: " .. rel, exists("WildFPS/" .. rel))
    end
end
check("TOC lists files", listed > 10, tostring(listed))

local function fileHas(path, needle)
    local s = read(path)
    return s ~= nil and s:find(needle, 1, true) ~= nil
end

check("Core version matches TOC", fileHas("WildFPS/Core.lua", 'FT.VERSION = "' .. tostring(version) .. '"'))
check("Core feature: situation profiles", fileHas("WildFPS/Core.lua", "FT.SITUATIONS"))
check("Core feature: adaptive tuning", fileHas("WildFPS/Adaptive.lua", "FT.AdaptTick"))
check("Core feature: stutter detector", fileHas("WildFPS/Detector.lua", "Detector"))
check("Core feature: stutter tracking", fileHas("WildFPS/Tracking.lua", "ns.Tracking"))
check("UI: stutter tab", fileHas("WildFPS/UI.lua", '"Stutter"'))
check("UI: new slash command", fileHas("WildFPS/UI.lua", '"/wildfps"'))
check("UI: movable minimap FPS", fileHas("WildFPS/UI.lua", "WildFPSMinimapFps")
    and fileHas("WildFPS/UI.lua", "Show FPS display on minimap")
    and fileHas("WildFPS/UI.lua", "OnDragStop"))
check("UI: opens stutter report", fileHas("WildFPS/UI.lua", "ns.Overlay:ShowExport"))
check("DB migration: adaptive settings", fileHas("WildFPS/Core.lua", "WFAdaptiveGraphicsDB"))
check("DB migration: stutter history", fileHas("WildFPS/Database.lua", "StutterAlertDB"))
check("Old stutter slash command still works", fileHas("WildFPS/Init.lua", '"/sa"'))
check("Old adaptive slash command still works", fileHas("WildFPS/UI.lua", '"/adaptive"'))

-- Contact information and old addon names must not remain in the package.
local forbidden = { "osiris", "Discord:", "Interface\\AddOns\\StutterAlert", "Interface\\AddOns\\WoWForeverAdaptiveGraphics" }
local luaFiles = {
    "Core.lua", "UI.lua", "Adaptive.lua", "Init.lua", "Launcher.lua", "Overlay.lua",
    "Database.lua", "Constants.lua", "Detector.lua", "Advisor.lua", "Errors.lua",
    "Tracking.lua", "Listeners.lua", "Settings.lua", "GraphicsInfo.lua", "Flavor.lua",
    "Locale.lua", "Data/ExternalScan.lua", "Data/GpuLog.lua",
}
for _, name in ipairs(luaFiles) do
    local s = read("WildFPS/" .. name) or ""
    for _, bad in ipairs(forbidden) do
        check("No '" .. bad .. "' in " .. name, not s:lower():find(bad:lower(), 1, true))
    end
end

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
