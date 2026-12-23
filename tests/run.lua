-- WildCity test suite. Runs with Lua 5.1: lua5.1 tests/run.lua
local root = arg[0] and arg[0]:match("^(.*)[/\\]tests[/\\]run%.lua$") or "."
package.path = root .. "/tests/?.lua;" .. package.path
local Mock = require("wow_mock")

local tests = {}
local function test(name, fn) tests[#tests + 1] = { name = name, fn = fn } end

local function eq(actual, expected, label)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", label or "value", tostring(expected), tostring(actual)), 2)
    end
end

local function truthy(value, label)
    if not value then error((label or "value") .. " is not true", 2) end
end

local function falsy(value, label)
    if value then error((label or "value") .. " is not false/nil, got " .. tostring(value), 2) end
end

local function contains(text, needle, label)
    if not tostring(text):find(needle, 1, true) then
        error(string.format("%s: %q not found in %q", label or "text", tostring(needle), tostring(text)), 2)
    end
end

local function lacks(text, needle, label)
    if tostring(text):find(needle, 1, true) then
        error(string.format("%s: %q unexpectedly found in %q", label or "text", tostring(needle), tostring(text)), 2)
    end
end

local function deepCopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = deepCopy(v) end
    return out
end

local NORMAL = {
    graphicsViewDistance = "7",
    graphicsEnvironmentDetail = "6",
    graphicsGroundClutter = "5",
    graphicsParticleDensity = "4",
    farclip = "9000",
    nameplateShowFriendlyPlayers = "1",
    graphicsShadowQuality = "3",
    graphicsSpellDensity = "4",
    groundEffectDensity = "128",
    groundEffectDist = "200",
    groundEffectFade = "180",
    weatherDensity = "2",
    lodObjectCullSize = "14",
    lodObjectFadeScale = "150",
}

local function newAddon(opts)
    opts = opts or {}
    local mock = Mock.new(opts)
    local ns = mock:Load(root)
    mock:Fire("PLAYER_LOGIN")
    return mock, ns
end

local function go(mock, id, zone, subzone)
    mock.map = id
    mock.zone = zone
    mock.subzone = subzone
    mock:Fire("ZONE_CHANGED_NEW_AREA")
end

local function run(mock, msg)
    -- SlashCmdList lives in the mock environment, not the test environment.
    local env = mock.env
    env.SlashCmdList.WILDCITY(msg)
end

-- Attach the env reference to each mock (Mock.new returns it; newAddon keeps it).
local baseNew = Mock.new
Mock.new = function(opts)
    local mock, env = baseNew(opts)
    mock.env = env
    return mock, env
end

local function assertCvars(mock, expected)
    for k, v in pairs(expected) do
        eq(mock.cvars[k], v, "cvar " .. k)
    end
end

local function assertAllNormal(mock)
    for k, v in pairs(NORMAL) do
        eq(mock.cvars[k], v, "normal cvar " .. k)
    end
end

-- 1. Fresh defaults and basic state.
test("fresh install outside city changes nothing", function()
    local mock, ns = newAddon()
    local d = ns.db()
    eq(d.enabled, true, "enabled default")
    eq(d.pauseSpy, true, "pauseSpy default")
    eq(d.lowMode, false, "lowMode default")
    eq(d.migrated, true, "migrated set")
    eq(ns.active, false, "active")
    eq(ns.preview, false, "preview")
    assertAllNormal(mock)
    eq(#mock.spy.calls, 0, "spy calls")
    run(mock, "status")
    contains(mock:LastPrint(), "enabled", "status enabled")
    contains(mock:LastPrint(), "normal settings now", "status normal")
end)

-- 2. Enter and leave a capital: exact restore, farclip last, Spy paused/resumed.
test("entering and leaving Stormwind lowers values and restores them exactly", function()
    local mock, ns = newAddon()
    go(mock, 1453, "Stormwind City")
    eq(ns.active, true, "active in capital")
    assertCvars(mock, {
        graphicsViewDistance = "3",
        graphicsEnvironmentDetail = "3",
        graphicsGroundClutter = "2",
        graphicsParticleDensity = "2",
        farclip = "3000",
        nameplateShowFriendlyPlayers = "1",
        graphicsShadowQuality = "3",
        graphicsSpellDensity = "4",
    })
    eq(#mock.setCvars, 5, "base cvars set")
    eq(mock.setCvars[#mock.setCvars].name, "farclip", "farclip last")
    eq(#mock.spy.calls, 1, "spy pause call")
    eq(mock.spy.calls[1].enable, false, "spy paused")
    eq(mock.spy.calls[1].hideMessage, true, "spy message hidden")
    eq(mock.spy.db.profile.Enabled, false, "spy profile off")
    local d = ns.db()
    eq(d.spyPaused, true, "spyPaused")
    eq(d.saved.graphicsViewDistance, "7", "saved view")
    eq(d.saved.farclip, "9000", "saved farclip")
    eq(d.saved.groundEffectDensity, "128", "saved grass density")
    eq(d.saved.weatherDensity, "2", "saved weather density")
    eq(d.saved.lodObjectCullSize, "14", "saved object detail")
    -- The mock engine rewrote the linked values when the preset sliders changed.
    eq(mock.cvars.groundEffectDensity, "16", "engine lowered grass in city")
    eq(mock.cvars.weatherDensity, "1", "engine lowered weather in city")
    eq(mock.cvars.lodObjectCullSize, "19", "engine lowered object detail in city")
    contains(mock:Chat(), "capital: city graphics, Spy paused.", "enter message")

    go(mock, 1429, "Elwynn Forest")
    eq(ns.active, false, "inactive after leaving")
    assertAllNormal(mock)
    eq(mock.spy.db.profile.Enabled, true, "spy back on")
    eq(#mock.spy.calls, 2, "spy resume call")
    eq(mock.spy.calls[2].enable, true, "spy resumed")
    eq(ns.db().saved, nil, "saved cleared")
    eq(ns.db().spyPaused, nil, "spyPaused cleared")
    contains(mock:Chat(), "your usual settings restored.", "leave message")

    -- Another update outside does nothing.
    local before = #mock.setCvars
    ns.update()
    eq(#mock.setCvars, before, "no extra SetCVar outside")
end)

-- 3. All six capitals plus disabled capital and reload inside a city.
test("all six capitals trigger; a disabled capital does not", function()
    local mapIds = { 1453, 1455, 1457, 1454, 1456, 1458 }
    for _, id in ipairs(mapIds) do
        local mock, ns = newAddon()
        go(mock, id, "Capital " .. id)
        eq(ns.active, true, "active map " .. id)
        go(mock, 1429, "Elwynn Forest")
        eq(ns.active, false, "left map " .. id)
        assertAllNormal(mock)
    end
    local mock, ns = newAddon()
    go(mock, 1454, "Orgrimmar")
    eq(ns.active, true, "orgrimmar active")
    run(mock, "off")
    run(mock, "on")
    ns.db().capitals[1454] = false
    ns.update()
    eq(ns.active, false, "disabled orgrimmar inactive")
    assertAllNormal(mock)
end)

test("reload or logout inside a city restores the values from before the city", function()
    local first, firstNs = newAddon()
    go(first, 1453, "Stormwind City")
    eq(firstNs.active, true, "first session active")
    local dbCopy = deepCopy(first.env.WildCityDB)
    local cvarsWhileInCity = deepCopy(first.cvars)
    eq(cvarsWhileInCity.graphicsViewDistance, "3", "stored city value")

    local second, secondNs = newAddon({
        map = 1453,
        zone = "Stormwind City",
        wildCityDB = dbCopy,
        cvars = cvarsWhileInCity,
        spyEnabled = false,
    })
    second:Fire("PLAYER_ENTERING_WORLD")
    eq(secondNs.active, true, "second session active")
    eq(second.spy.db.profile.Enabled, false, "spy stays paused after reload")
    eq(#second.spy.calls, 0, "no extra spy pause on reload")
    eq(secondNs.db().saved.graphicsViewDistance, "7", "original saved value kept")
    eq(secondNs.db().saved.farclip, "9000", "original saved farclip kept")

    go(second, 1429, "Elwynn Forest")
    eq(secondNs.active, false, "left city after reload")
    assertAllNormal(second)
    eq(second.spy.db.profile.Enabled, true, "spy resumed after reload")
end)

-- 4. Combat delay.
test("changes wait for combat to end", function()
    local mock, ns = newAddon()
    mock.inCombat = true
    go(mock, 1453, "Stormwind City")
    eq(ns.active, false, "not active in combat")
    assertAllNormal(mock)
    eq(mock.spy.db.profile.Enabled, true, "spy not paused in combat")
    contains(ns.statusText(), "combat", "status mentions combat")

    mock.inCombat = false
    mock:Fire("PLAYER_REGEN_ENABLED")
    eq(ns.active, true, "active after combat")
    eq(mock.cvars.graphicsViewDistance, "3", "city value applied after combat")
    eq(mock.spy.db.profile.Enabled, false, "spy paused after combat")

    mock.inCombat = true
    go(mock, 1429, "Elwynn Forest")
    eq(ns.active, true, "still active while leaving in combat")
    eq(mock.cvars.graphicsViewDistance, "3", "value held during combat")
    mock.inCombat = false
    mock:Fire("PLAYER_REGEN_ENABLED")
    eq(ns.active, false, "restored after combat")
    assertAllNormal(mock)
end)

-- 5. Spy edge cases (missing Spy, Spy off before entry, outside changes while paused).
test("Spy already off stays off; missing Spy is harmless", function()
    local mock, ns = newAddon({ spyEnabled = false })
    go(mock, 1453, "Stormwind City")
    eq(ns.active, true, "active")
    eq(#mock.spy.calls, 0, "no spy calls")
    eq(ns.db().spyPaused, nil, "not paused by WildCity")
    go(mock, 1429, "Elwynn Forest")
    eq(#mock.spy.calls, 0, "still no spy calls")
    eq(mock.spy.db.profile.Enabled, false, "spy stays off")
    lacks(mock:Chat(), "Spy paused", "no spy pause message")

    local mock2, ns2 = newAddon({ spy = false })
    go(mock2, 1453, "Stormwind City")
    eq(ns2.active, true, "active without Spy")
    eq(mock2.cvars.graphicsViewDistance, "3", "values apply without Spy")
    go(mock2, 1429, "Elwynn Forest")
    assertAllNormal(mock2)
end)

test("Spy handoff: an outside Spy change inside the city is respected on leaving", function()
    -- Player turns Spy back on inside the city: leaving must not pause or change it.
    local mock, ns = newAddon()
    go(mock, 1453, "Stormwind City")
    eq(ns.db().spyPaused, true, "paused on entry")
    mock.spy:EnableSpy(true, true) -- player uses Spy
    eq(ns.db().spyPaused, nil, "ownership cleared when Spy is enabled")
    eq(mock.spy.db.profile.Enabled, true, "spy on")
    local callsBeforeLeave = #mock.spy.calls
    go(mock, 1429, "Elwynn Forest")
    eq(#mock.spy.calls, callsBeforeLeave, "leave does not touch Spy")
    eq(mock.spy.db.profile.Enabled, true, "spy stays on")

    -- Player turns Spy off by hand while WildCity had paused it: leaving must leave it off.
    local mock2, ns2 = newAddon()
    go(mock2, 1453, "Stormwind City")
    eq(ns2.db().spyPaused, true, "paused on entry")
    mock2.spy:EnableSpy(false, true) -- player hides Spy again by hand
    eq(ns2.db().spyPaused, nil, "ownership cleared by manual Spy off")
    local calls2 = #mock2.spy.calls
    go(mock2, 1429, "Elwynn Forest")
    eq(#mock2.spy.calls, calls2, "leave does not turn Spy on")
    eq(mock2.spy.db.profile.Enabled, false, "spy stays off")

    -- Player turns Spy on and then off again inside the city: leaving keeps it off.
    local mock3, ns3 = newAddon()
    go(mock3, 1453, "Stormwind City")
    mock3.spy:EnableSpy(true, true)
    mock3.spy:EnableSpy(false, true)
    eq(ns3.db().spyPaused, nil, "ownership stays cleared")
    local calls3 = #mock3.spy.calls
    go(mock3, 1429, "Elwynn Forest")
    eq(#mock3.spy.calls, calls3, "leave does not touch Spy")
    eq(mock3.spy.db.profile.Enabled, false, "spy stays off")
end)

test("Pause Spy option can be turned off and on while in the city", function()
    local mock, ns = newAddon()
    go(mock, 1453, "Stormwind City")
    eq(mock.spy.db.profile.Enabled, false, "paused on entry")
    ns.db().pauseSpy = false
    ns.update(true)
    eq(mock.spy.db.profile.Enabled, true, "Spy resumed when option turned off")
    eq(ns.db().spyPaused, nil, "not paused")
    eq(mock.cvars.graphicsViewDistance, "3", "graphics still low")
    ns.db().pauseSpy = true
    ns.update(true)
    eq(mock.spy.db.profile.Enabled, false, "Spy paused again")
    eq(ns.db().spyPaused, true, "paused flag set")
    ns.db().pauseSpy = false
    ns.update(true)
    go(mock, 1429, "Elwynn Forest")
    eq(mock.spy.db.profile.Enabled, true, "Spy on after leaving")
    assertAllNormal(mock)
end)

-- 6. Commands and legacy aliases.
test("commands on, off, toggle, status and legacy aliases work", function()
    local mock, ns = newAddon()
    run(mock, "off")
    eq(ns.db().enabled, false, "off disables")
    eq(ns.active, false, "off inactive")
    run(mock, "on")
    eq(ns.db().enabled, true, "on enables")
    run(mock, "toggle")
    eq(ns.db().enabled, false, "toggle disables")
    run(mock, "toggle")
    eq(ns.db().enabled, true, "toggle enables")
    run(mock, "status")
    contains(mock:LastPrint(), "enabled", "status line")

    -- Legacy slash entries call the same handler in WoW; check the aliases are declared.
    for _, key in ipairs({ "SLASH_WILDCITY1", "SLASH_WILDCITY2", "SLASH_WILDCITY3", "SLASH_WILDCITY4" }) do
        truthy(mock.env[key], key .. " declared")
    end
    eq(mock.env.SLASH_WILDCITY3, "/citymode", "legacy /citymode")
    eq(mock.env.SLASH_WILDCITY4, "/cm", "legacy /cm")

    -- Off in the city restores; on in the city applies again.
    go(mock, 1453, "Stormwind City")
    eq(ns.active, true, "active in city")
    run(mock, "off")
    eq(ns.active, false, "off restores in city")
    assertAllNormal(mock)
    eq(mock.spy.db.profile.Enabled, true, "spy resumed on off")
    run(mock, "on")
    eq(ns.active, true, "on applies in city")
    eq(mock.cvars.graphicsViewDistance, "3", "low again")
    run(mock, "status")
    contains(mock:LastPrint(), "city graphics now", "status in city")

    run(mock, "")
    eq(mock.openedCategory, 1, "empty command opens options")
    run(mock, "unknown-word")
    eq(mock.openedCategory, 1, "unknown command opens options")
end)

-- 7. Low mode anywhere.
test("low mode applies in any zone, survives zone changes, and restores on off", function()
    local mock, ns = newAddon()
    run(mock, "low")
    eq(ns.db().lowMode, true, "low mode on")
    eq(ns.active, true, "active outside city")
    eq(mock.cvars.graphicsViewDistance, "3", "values applied outside")
    eq(mock.spy.db.profile.Enabled, false, "Spy paused in low mode")
    contains(mock:Chat(), "low mode on (any zone).", "low on message")
    contains(mock:Chat(), "low mode: city graphics, Spy paused.", "apply message")

    go(mock, 1453, "Stormwind City")
    eq(ns.active, true, "still active in city")
    local applies = #mock.setCvars
    go(mock, 1429, "Elwynn Forest")
    eq(ns.active, true, "still active after leaving city")
    eq(#mock.setCvars, applies, "no extra apply on zone change")
    eq(mock.cvars.graphicsViewDistance, "3", "values stay low")

    run(mock, "low off")
    eq(ns.db().lowMode, false, "low mode off")
    eq(ns.active, false, "inactive")
    assertAllNormal(mock)
    eq(mock.spy.db.profile.Enabled, true, "Spy resumed")
    contains(mock:Chat(), "low mode off.", "low off message")
    contains(mock:Chat(), "your usual settings restored.", "restore after low off")

    run(mock, "low")
    eq(ns.active, true, "low on again")
    run(mock, "off")
    eq(ns.db().enabled, false, "off disables city mode")
    eq(ns.db().lowMode, false, "off also clears low mode")
    eq(ns.active, false, "off restores everything")
    assertAllNormal(mock)
    run(mock, "low bogus")
    contains(mock:Chat(), "/wildcity low [on|off]", "bad argument prints help")
end)

test("low mode survives reload and restores later", function()
    local first, firstNs = newAddon()
    run(first, "low")
    eq(firstNs.active, true, "low active")
    local dbCopy = deepCopy(first.env.WildCityDB)
    local cvarsWhileLow = deepCopy(first.cvars)
    local second, secondNs = newAddon({
        wildCityDB = dbCopy,
        cvars = cvarsWhileLow,
        spyEnabled = false,
    })
    second:Fire("PLAYER_ENTERING_WORLD")
    eq(secondNs.active, true, "low active after reload")
    eq(secondNs.db().lowMode, true, "lowMode kept")
    run(second, "low off")
    eq(secondNs.active, false, "inactive after low off")
    assertAllNormal(second)
    eq(second.spy.db.profile.Enabled, true, "Spy resumed after reload and low off")
end)

-- 8. Temporary normal graphics.
test("preview restores normal graphics for a moment and returns to city mode", function()
    local mock, ns = newAddon()
    go(mock, 1453, "Stormwind City")
    eq(ns.active, true, "city active")
    run(mock, "normal")
    eq(ns.preview, true, "preview on")
    eq(ns.active, false, "preview inactive")
    assertAllNormal(mock)
    eq(mock.spy.db.profile.Enabled, true, "Spy on during preview")
    contains(mock:LastPrint(), "normal graphics on for now", "preview message")

    -- Zone events inside the city do not bring the low preset back.
    go(mock, 1453, "Stormwind City")
    eq(ns.preview, true, "preview still on")
    assertAllNormal(mock)

    run(mock, "normal")
    eq(ns.preview, false, "preview off")
    eq(ns.active, true, "city active again")
    eq(mock.cvars.graphicsViewDistance, "3", "low values back")
    eq(mock.spy.db.profile.Enabled, false, "Spy paused again")

    -- Keybind equivalent: the same slash command toggles preview.
    run(mock, "normal")
    eq(ns.preview, true, "keybind command turns preview on")
    run(mock, "normal off")
    eq(ns.preview, false, "explicit normal off")
    eq(ns.active, true, "city active after normal off")

    -- Leaving the city while previewing clears preview; re-entering applies normally.
    run(mock, "normal")
    go(mock, 1429, "Elwynn Forest")
    eq(ns.preview, false, "preview clears on leaving")
    eq(ns.active, false, "inactive outside")
    assertAllNormal(mock)
    go(mock, 1453, "Stormwind City")
    eq(ns.active, true, "re-entry applies without extra key")

    -- Outside a chosen zone, preview does nothing.
    local mock2, ns2 = newAddon()
    run(mock2, "normal")
    eq(ns2.preview, false, "no preview outside")
    contains(mock2:LastPrint(), "not lowering", "outside preview explanation")

    -- In low mode, preview works anywhere.
    run(mock2, "low")
    run(mock2, "normal")
    eq(ns2.preview, true, "preview in low mode")
    eq(ns2.active, false, "preview restored low mode")
    assertAllNormal(mock2)
    run(mock2, "normal")
    eq(ns2.active, true, "low mode back")
    eq(mock2.cvars.graphicsViewDistance, "3", "low values back")
end)

-- 9. Optional extra CPU CVars.
test("optional extra CVars save, apply, restore, and can be turned off in city", function()
    local mock, ns = newAddon()
    go(mock, 1453, "Stormwind City")
    assertCvars(mock, { nameplateShowFriendlyPlayers = "1", graphicsShadowQuality = "3", graphicsSpellDensity = "4" })
    eq(ns.db().saved.nameplateShowFriendlyPlayers, nil, "extra not saved when off")

    local d = ns.db()
    d.extras.nameplates = true
    d.extras.shadows = true
    d.extras.spellEffects = true
    ns.update(true)
    assertCvars(mock, { nameplateShowFriendlyPlayers = "0", graphicsShadowQuality = "0", graphicsSpellDensity = "0" })
    eq(d.saved.nameplateShowFriendlyPlayers, "1", "nameplate saved")
    eq(d.saved.graphicsShadowQuality, "3", "shadow saved")
    eq(d.saved.graphicsSpellDensity, "4", "spell saved")
    eq(mock.setCvars[#mock.setCvars].name, "farclip", "farclip still last with extras")

    -- Turning one extra off restores only that value while still in the city.
    d.extras.shadows = false
    ns.update(true)
    eq(mock.cvars.graphicsShadowQuality, "3", "shadows restored")
    eq(d.saved.graphicsShadowQuality, nil, "shadow no longer saved")
    eq(mock.cvars.nameplateShowFriendlyPlayers, "0", "nameplates still low")
    eq(mock.cvars.graphicsSpellDensity, "0", "spell effects still low")

    go(mock, 1429, "Elwynn Forest")
    assertAllNormal(mock)
    eq(d.saved, nil, "saved cleared")
end)

test("missing optional CVar is skipped without error", function()
    local mock, ns = newAddon({ spy = false })
    mock.cvars.graphicsSpellDensity = nil
    ns.db().extras.spellEffects = true
    go(mock, 1453, "Stormwind City")
    eq(ns.active, true, "active")
    eq(ns.db().saved.graphicsSpellDensity, nil, "missing cvar not saved")
    eq(mock.cvars.graphicsViewDistance, "3", "other values applied")
    ns.db().extras.spellEffects = false
    ns.update(true)
    go(mock, 1429, "Elwynn Forest")
    assertCvars(mock, { graphicsViewDistance = "7", graphicsEnvironmentDetail = "6", graphicsGroundClutter = "5", graphicsParticleDensity = "4", farclip = "9000" })
end)

-- 10. Extra zones and detection fallback.
test("extra zones can be added and removed, and trigger like capitals", function()
    local mock, ns = newAddon({ map = 9999, zone = "Gadgetzan", subzone = "Gadgetzan" })
    eq(ns.active, false, "not active before adding")
    run(mock, "add")
    eq(#ns.db().extraZones, 1, "one extra zone")
    eq(ns.db().extraZones[1].id, 9999, "extra zone id")
    eq(ns.db().extraZones[1].name, "Gadgetzan", "extra zone name")
    eq(ns.active, true, "extra zone applies at once")
    eq(mock.cvars.graphicsViewDistance, "3", "lowered in extra zone")
    contains(mock:Chat(), "extra zone added: Gadgetzan", "add message")
    contains(mock:LastPrint(), "extra zone: city graphics", "extra zone apply message")

    run(mock, "add")
    eq(#ns.db().extraZones, 1, "duplicate ignored")
    contains(mock:LastPrint(), "already in the extra list", "duplicate message")

    go(mock, 1000, "Tanaris")
    eq(ns.active, false, "left extra zone restores")
    assertAllNormal(mock)

    -- Unknown map ID with the stored zone name still matches by name.
    go(mock, 123456, "Gadgetzan")
    eq(ns.active, true, "extra zone matched by name fallback")

    run(mock, "remove")
    eq(#ns.db().extraZones, 0, "extra zone removed")
    eq(ns.active, false, "removed zone restores at once")
    assertAllNormal(mock)
    run(mock, "remove")
    contains(mock:LastPrint(), "not in the extra list", "remove missing message")

    -- Extra zone stored with no map ID matches by name only.
    table.insert(ns.db().extraZones, { name = "Booty Bay" })
    go(mock, nil, "Booty Bay")
    eq(ns.active, true, "name-only extra zone works")
    go(mock, nil, "Elwynn Forest")
    eq(ns.active, false, "left name-only extra zone")
end)

test("zone-name fallback detects capitals when the map lookup fails", function()
    local mock, ns = newAddon({ map = 1453, zone = "Stormwind City" })
    -- Start outside by disabling the map lookup and setting a neutral zone.
    mock.map = nil
    mock.zone = "Elwynn Forest"
    ns.update()
    eq(ns.active, false, "outside")
    mock.zone = "Stormwind City"
    mock:Fire("ZONE_CHANGED")
    eq(ns.active, true, "fallback matches Stormwind City")
    go(mock, 12345, "Orgrimmar")
    eq(ns.active, true, "unknown map matches Orgrimmar by name")
    go(mock, nil, "Ciudad de Ventormenta")
    eq(ns.active, true, "Spanish zone name matches")
    go(mock, nil, "Darnassus")
    eq(ns.active, true, "Darnassus matches")

    -- A disabled capital stays off even when the fallback name matches.
    ns.db().capitals[1457] = false
    go(mock, nil, "Darnassus")
    eq(ns.active, false, "disabled capital stays off via fallback")
    assertAllNormal(mock)
end)

test("a capital cannot be added as an extra zone", function()
    local mock, ns = newAddon({ map = 1453, zone = "Stormwind City" })
    run(mock, "add")
    eq(#ns.db().extraZones, 0, "capital not added")
    contains(mock:LastPrint(), "use the Capitals list", "capital add blocked")
end)

-- 11. Migration.
test("settings migrate once from CityMode and ModoCiudad without clearing old data", function()
    local oldCityMode = {
        enabled = false,
        city = { graphicsViewDistance = 2, farclip = 4000 },
        capitals = { [1453] = false },
    }
    local oldModo = {
        saved = { graphicsViewDistance = "9", farclip = "8000" },
        spyPaused = true,
    }
    local mock, ns = newAddon({
        wildCityDB = nil,
        cityModeDB = oldCityMode,
        modoCiudadDB = oldModo,
    })
    local d = ns.db()
    eq(d.enabled, false, "CityMode enabled copied")
    eq(d.city.graphicsViewDistance, 2, "CityMode city value copied")
    eq(d.city.farclip, 4000, "CityMode farclip copied")
    eq(d.city.graphicsGroundClutter, 2, "new missing value uses WildCity default")
    eq(d.capitals[1453], false, "CityMode capital choice copied")
    eq(d.capitals[1454], true, "missing capital uses default")
    eq(d.saved.graphicsViewDistance, "9", "ModoCiudad saved value copied")
    eq(d.saved.farclip, "8000", "ModoCiudad saved farclip copied")
    eq(d.spyPaused, true, "ModoCiudad spy pause copied")
    eq(oldCityMode.enabled, false, "old CityMode DB kept")
    eq(oldCityMode.city.graphicsViewDistance, 2, "old CityMode city kept")
    eq(oldModo.saved.graphicsViewDistance, "9", "old ModoCiudad DB kept")
    eq(d.saved ~= oldModo.saved, true, "saved values are a copy, not shared")

    -- Old data lets the first update restore the player's values.
    ns.update()
    eq(mock.cvars.graphicsViewDistance, "9", "restored ModoCiudad view")
    eq(mock.cvars.farclip, "8000", "restored ModoCiudad farclip")
    eq(d.saved, nil, "saved cleared after restore")
    eq(d.spyPaused, nil, "spyPaused cleared after restore")
    eq(mock.spy.db.profile.Enabled, true, "Spy resumed")

    -- The old ModoCiudad saved values must not come back on the next call.
    ns.db()
    eq(ns.db().saved, nil, "old saved values not copied again")
    eq(oldModo.saved.graphicsViewDistance, "9", "old ModoCiudad DB still intact")
end)

test("ModoCiudad-only install migrates saved state cleanly", function()
    local oldModo = { saved = { graphicsViewDistance = "8", farclip = "7000" }, spyPaused = true }
    local mock, ns = newAddon({
        map = 1453,
        zone = "Stormwind City",
        modoCiudadDB = oldModo,
    })
    ns.update()
    eq(ns.active, true, "active in Stormwind")
    eq(ns.db().saved.graphicsViewDistance, "8", "original saved value kept")
    go(mock, 1429, "Elwynn Forest")
    assertCvars(mock, { graphicsViewDistance = "8", farclip = "7000" })
    eq(mock.spy.db.profile.Enabled, true, "Spy on after leaving")
end)

-- 12. Conflict guard.
test("CityMode or ModoCiudad loaded beside WildCity turns WildCity off and restores old saved values", function()
    local mock, ns = newAddon({
        map = 1453,
        zone = "Stormwind City",
        addons = {
            { name = "WildCity", title = "WildCity", loaded = true },
            { name = "CityMode", title = "CityMode", loaded = true },
        },
        wildCityDB = {
            migrated = true,
            enabled = true,
            saved = {
                graphicsViewDistance = "7", graphicsEnvironmentDetail = "6", graphicsGroundClutter = "5",
                graphicsParticleDensity = "4", farclip = "9000",
                groundEffectDensity = "128", groundEffectDist = "200", groundEffectFade = "180",
                weatherDensity = "2", lodObjectCullSize = "14", lodObjectFadeScale = "150",
            },
            spyPaused = true,
        },
        cvars = { graphicsViewDistance = "3", graphicsEnvironmentDetail = "3", graphicsGroundClutter = "2", graphicsParticleDensity = "2", farclip = "3000" },
        spyEnabled = false,
    })
    eq(ns.conflictAddon, "CityMode", "conflict detected")
    eq(ns.active, false, "WildCity off on conflict")
    assertAllNormal(mock)
    eq(mock.spy.db.profile.Enabled, true, "Spy resumed on conflict")
    contains(mock:Chat(), "CityMode is also loaded. WildCity is off.", "conflict warning")

    mock:Fire("PLAYER_ENTERING_WORLD")
    eq(ns.active, false, "stays off in city")
    assertAllNormal(mock)
    run(mock, "low")
    eq(ns.db().lowMode, false, "low mode blocked on conflict")
    contains(mock:LastPrint(), "CityMode is also loaded", "low mode warning")
    run(mock, "debug")
    contains(mock:Chat(), "conflict=CityMode", "debug shows conflict")
    contains(ns.statusText(), "CityMode is also loaded", "status text shows conflict")

    local mock2, ns2 = newAddon({
        addons = {
            { name = "WildCity", title = "WildCity", loaded = true },
            { name = "ModoCiudad", title = "Modo Ciudad", loaded = true },
        },
    })
    eq(ns2.conflictAddon, "ModoCiudad", "Modo Ciudad title detected")
    local mock3, ns3 = newAddon({
        map = 1453,
        zone = "Stormwind City",
        addons = {
            { name = "WildCity", title = "WildCity", loaded = true },
            { name = "CityMode", title = "CityMode", loaded = false },
        },
    })
    eq(ns3.conflictAddon, nil, "disabled old addon is not a conflict")
    mock3:Fire("PLAYER_ENTERING_WORLD")
    eq(ns3.active, true, "normal operation when old addon is disabled")
end)

-- 13. Debug report.
test("debug report prints version, state, zone, Spy, CVars and extras even with chat off", function()
    local mock, ns = newAddon({ map = 1453, zone = "Stormwind City", subzone = "Trade District", fps = 47 })
    ns.db().chat = false
    go(mock, 1453, "Stormwind City", "Trade District")
    local before = #mock.prints
    run(mock, "debug")
    truthy(#mock.prints > before, "debug printed with chat off")
    local text = mock:Chat()
    contains(text, "version=1.1.3", "debug version")
    contains(text, "enabled=true active=true lowMode=false preview=false conflict=none pending=false", "debug state")
    contains(text, 'zone="Stormwind City" map=1453 subzone="Trade District" trigger=capital fps=47', "debug zone")
    contains(text, "spy loaded=true enabled=false paused=true", "debug spy")
    contains(text, "foreverVisuals loaded=false protect=false", "debug forever visuals state")
    contains(text, "graphicsViewDistance=3,saved=7", "debug cvar saved")
    contains(text, "groundEffectDensity=16,saved=128", "debug linked cvar saved")
    contains(text, "farclip=3000,saved=9000", "debug farclip saved")
    contains(text, "extras: nameplates=false shadows=false spellEffects=false", "debug extras")
    contains(text, "extraZones: none", "debug extra zones")
end)

-- 14. Options panel controls.
test("options panel checkboxes, sliders and zone buttons update settings", function()
    local mock, ns = newAddon({ map = 9999, zone = "Gadgetzan" })
    truthy(mock.categoryFrame, "panel registered in Settings")
    truthy(mock:FindCheckbox("Enabled"), "Enabled checkbox")
    truthy(mock:FindCheckbox("Pause Spy in capitals"), "Pause Spy checkbox")
    truthy(mock:FindCheckbox("Chat messages"), "Chat checkbox")
    truthy(mock:FindCheckbox("Stormwind"), "Stormwind checkbox")
    truthy(mock:FindCheckbox("Hide friendly nameplates"), "nameplates checkbox")
    truthy(mock:FindCheckbox("Lower shadows"), "shadows checkbox")
    truthy(mock:FindCheckbox("Lower spell effects"), "spell effects checkbox")

    -- Extra savings checkbox saves and applies when in a chosen zone.
    mock:FindCheckbox("Hide friendly nameplates"):Click(true)
    eq(ns.db().extras.nameplates, true, "nameplates option on")
    go(mock, 1453, "Stormwind City")
    eq(mock.cvars.nameplateShowFriendlyPlayers, "0", "nameplates hidden in city")

    -- Turning a capital off in options applies at once (we are inside Stormwind).
    mock:FindCheckbox("Stormwind"):Click(false)
    eq(ns.db().capitals[1453], false, "Stormwind option off")
    eq(ns.active, false, "leaving trigger restores at once")
    assertCvars(mock, { graphicsViewDistance = "7", nameplateShowFriendlyPlayers = "1" })
    mock:FindCheckbox("Stormwind"):Click(true)
    eq(ns.active, true, "capital back on applies at once")
    eq(mock.cvars.graphicsViewDistance, "3", "values low again")

    -- Slider changes the city value and applies while in city.
    local slider = mock:FindSlider("View distance")
    truthy(slider, "view distance slider")
    slider:SetUserValue(5)
    eq(ns.db().city.graphicsViewDistance, 5, "slider stored")
    eq(mock.cvars.graphicsViewDistance, "5", "slider applied")

    -- Chat checkbox stops automatic messages.
    local before = #mock.prints
    mock:FindCheckbox("Chat messages"):Click(false)
    go(mock, 1429, "Elwynn Forest")
    eq(#mock.prints, before, "no automatic chat with chat off")

    -- Extra zone buttons.
    mock.map = 9999; mock.zone = "Gadgetzan"
    ns.panelRefresh()
    mock:FindButton("Add current zone"):Click()
    eq(#ns.db().extraZones, 1, "button adds extra zone")
    eq(ns.active, true, "extra zone active")
    mock:FindButton("Remove current zone"):Click()
    eq(#ns.db().extraZones, 0, "button removes extra zone")
    eq(ns.active, false, "removed zone restores")
    assertAllNormal(mock)
end)

-- 14b. ForeverVisuals compatibility.
test("ForeverVisuals compatibility: linked CVars survive a city and Protect Values keeps newer choices", function()
    local addons = {
        { name = "WildCity", title = "WildCity", loaded = true },
        { name = "ForeverVisuals", title = "ForeverVisuals", loaded = true },
    }
    -- Protect Values off: WildCity restores the player's ForeverVisuals values after the city.
    local mock, ns = newAddon({
        addons = addons,
        foreverVisualsDB = { reapply = false, values = { groundEffectDensity = 128 } },
    })
    go(mock, 1453, "Stormwind City")
    eq(ns.db().saved.groundEffectDensity, "128", "saved ForeverVisuals grass")
    eq(mock.cvars.groundEffectDensity, "16", "city lowered grass")
    -- With Protect Values off, ForeverVisuals takes over the city values while inside.
    mock.env.ForeverVisualsDB.values = {
        groundEffectDensity = 16, groundEffectDist = 70, groundEffectFade = 60,
        weatherDensity = 1, lodObjectCullSize = 19, lodObjectFadeScale = 90,
    }
    go(mock, 1429, "Elwynn Forest")
    assertAllNormal(mock)
    eq(ns.db().saved, nil, "saved cleared")

    -- Protect Values on: a newer ForeverVisuals choice made inside the city is kept.
    local mock2, ns2 = newAddon({
        addons = addons,
        foreverVisualsDB = { reapply = true, values = { groundEffectDensity = 128 } },
    })
    go(mock2, 1453, "Stormwind City")
    eq(ns2.db().saved.groundEffectDensity, "128", "saved ForeverVisuals grass 2")
    -- Player applies a ForeverVisuals preset inside the city.
    mock2.cvars.groundEffectDensity = "256"
    mock2.cvars.groundEffectDist = "500"
    mock2.cvars.groundEffectFade = "370"
    mock2.cvars.weatherDensity = "3"
    mock2.cvars.lodObjectCullSize = "8"
    mock2.cvars.lodObjectFadeScale = "200"
    go(mock2, 1429, "Elwynn Forest")
    assertCvars(mock2, {
        groundEffectDensity = "256", groundEffectDist = "500", groundEffectFade = "370",
        weatherDensity = "3", lodObjectCullSize = "8", lodObjectFadeScale = "200",
        graphicsViewDistance = "7", farclip = "9000",
    })
    run(mock2, "debug")
    contains(mock2:Chat(), "foreverVisuals loaded=true protect=true", "debug ForeverVisuals state")
end)

-- 15. Key binding declarations and package files.
test("key binding labels, automatic Bindings.xml and TOC entries are present", function()
    local mock, ns = newAddon()
    truthy(mock.env.BINDING_HEADER_WILDCITY, "binding header")
    truthy(mock.env.BINDING_NAME_WILDCITY_LOWMODE, "low mode binding name")
    truthy(mock.env.BINDING_NAME_WILDCITY_NORMAL, "normal graphics binding name")
    local f = assert(io.open(root .. "/WildCity/WildCity.toc", "rb"))
    local toc = f:read("*a")
    f:close()
    contains(toc, "## Version: 1.1.3", "TOC version")
    contains(toc, "WildCity.lua", "TOC WildCity.lua")
    contains(toc, "Options.lua", "TOC Options.lua")
    -- WoW loads Bindings.xml automatically. Listing it in the TOC loads it twice and prints XML warnings.
    lacks(toc, "Bindings.xml", "TOC must not list Bindings.xml")
    local b = assert(io.open(root .. "/WildCity/Bindings.xml", "rb"))
    local bindings = b:read("*a")
    b:close()
    contains(bindings, 'SlashCmdList["WILDCITY"]("low")', "low binding")
    contains(bindings, 'SlashCmdList["WILDCITY"]("normal")', "normal binding")
    -- Each Binding with header= registers the header. Only the first binding must set it.
    local _, headerCount = bindings:gsub('header="WILDCITY"', "")
    eq(headerCount, 1, "WILDCITY header declared once")
    eq(mock.env.SLASH_WILDCITY1, "/wildcity", "slash /wildcity")
    eq(mock.env.SLASH_WILDCITY2, "/wc", "slash /wc")
    eq(ns.version(), "1.1.3", "version metadata")
end)

-- Run all tests.
local passed, failed = 0, 0
for _, t in ipairs(tests) do
    local ok, err = pcall(t.fn)
    if ok then
        passed = passed + 1
        print("ok " .. passed .. " - " .. t.name)
    else
        failed = failed + 1
        print("not ok - " .. t.name)
        print("  " .. tostring(err))
    end
end
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
