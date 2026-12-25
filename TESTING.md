# WildCity 1.2.3 test plan

WildCity 1.2.3 has automated Lua 5.1 tests for its logic. It has **not** been tested in the live WoW Forever client yet. Use this checklist on a real client and record the results. First test capital mode (the default), then test the optional Adaptive Graphics section.

## Before you start

1. Install the `WildCity` folder from the ZIP into `_forever_\Interface\AddOns`.
2. Restart the game if this is a new addon folder.
3. Turn on Spy (Forever) if you want to test Spy pausing.
4. Note your normal values for view distance, environment detail, ground clutter, particle density and draw distance (farclip). Write them down, or run `/wildcity debug` before you enter a city.
5. Open Game Menu > Options > Key Bindings > **WildCity** and bind the two actions for the key tests. Check that no `LUA_WARNING` lines about `Bindings.xml`, `Unrecognized XML: Binding`, or `Binding header WILDCITY` appear in chat or the error log. The WildCity header must appear once.

Run `/wildcity debug` after each step and keep the output for any failure. It prints even when chat messages are off.

## Functional checklist

### Basic enter and leave

- [ ] Stand outside a capital (for example Elwynn Forest). Run `/wildcity status`. It should say enabled and "normal settings now".
- [ ] Enter Stormwind. You should see "capital: city graphics, Spy paused." (if Spy is on).
- [ ] Run `/wildcity debug`. The five city CVars should show the city values, and each should show `saved=` with your normal value.
- [ ] Leave Stormwind. Your five values should return to the exact numbers you wrote down. `/wildcity debug` should show `saved=-` for each CVar and `spy ... paused=false`.
- [ ] Repeat enter/leave for each capital you use: Ironforge, Darnassus, Orgrimmar, Thunder Bluff, Undercity.
- [ ] Turn one capital off in the WildCity settings, enter it, and confirm that nothing changes. Turn it back on while inside and confirm the values apply at once.

### Reload and logout in a city

- [ ] Enter Stormwind and confirm city mode is active. Run `/reload`. After the reload, city mode should still be active, and leaving Stormwind must restore your **normal** values, not the city values.
- [ ] Enter Stormwind, log out, log in, and leave. Your normal values must return. If you can, also check that turning the addon off at the character screen and logging back in leaves the low values (see "Recovery" below).

### Combat edge

- [ ] Enter a capital while in combat, if you can (for example during a duel or another combat state). Nothing should change until combat ends. After combat, city mode should apply.
- [ ] Leave a capital while in combat. Your low values should stay until combat ends, then restore.

### Spy

- [ ] With Spy off before you enter a capital, enter and leave. Spy must stay off and WildCity must not turn it on.
- [ ] With Spy on before you enter, enter a capital. Spy should pause. Turn Spy back on inside the city. Leave the city. Spy must stay on and WildCity must not touch it.
- [ ] With Spy paused by WildCity, turn Spy off by hand inside the city. Leave the city. Spy must stay off.
- [ ] With Spy paused by WildCity, turn "Pause Spy in capitals" off in the WildCity settings while still inside. Spy should resume at once. Turn it back on: Spy should pause again.

### Extra savings (optional)

- [ ] In the WildCity settings, tick "Hide friendly nameplates". While in a capital, friendly player nameplates and friendly NPC nameplates should both hide (no half-hidden names); enemy nameplates should keep their normal setting. Leave the capital: your own nameplate settings must return.
- [ ] Tick "Lower shadows" and "Lower spell effects". Check that shadows and spell effects get lighter in the city.
- [ ] Untick one of these options while in a capital. Only that value should return to normal at once.
- [ ] Leave the city. All normal values must return.

### Low mode anywhere

- [ ] Outside a capital, tick "Low mode in any zone" in the WildCity settings (or press the "toggle low mode anywhere" key, or run `/wildcity low`). The city values should apply, Spy should pause, and you should see "modo bajo" / "low mode on (any zone)." and "low mode: city graphics, Spy paused."
- [ ] Enter and leave a capital while low mode is on. Settings must stay low.
- [ ] Untick "Low mode in any zone" (or press the key again, or run `/wildcity low off`). Your exact normal values must return and Spy must resume, and the checkbox must be empty.
- [ ] Run `/wildcity low`, then `/reload`. Low mode should still be on after the reload. Run `/wildcity low off`: your normal values must return.

### Temporary normal graphics

- [ ] In a capital (or in low mode), tick "Show normal graphics for now" in the WildCity settings (or press the "show normal graphics for a moment" key, or run `/wildcity normal`). Your normal values should return and Spy should resume. You should see "normal graphics on for now." and the checkbox must be ticked.
- [ ] Untick the checkbox (or press the key again). The low preset should return and the checkbox must be empty.
- [ ] Turn preview on in a capital, then leave the city. Preview should clear by itself. Re-enter the city: low settings should apply without pressing the key again.
- [ ] Outside a capital with low mode off, press the preview key. Nothing should change; the chat should say WildCity is not lowering your graphics now.

### Extra zones

- [ ] Go to a busy non-capital hub (for example Gadgetzan, Booty Bay or Goldshire) and run `/wildcity add`. The zone should be added and the low preset should apply at once. You should see "extra zone: city graphics".
- [ ] Run `/wildcity add` again. It should say the zone is already in the list.
- [ ] Leave the zone. Your normal values must return. Re-enter: the low preset should apply.
- [ ] Run `/wildcity remove` inside that zone. The zone should leave the list and your normal values should return.
- [ ] Add a zone with the "Add current zone" button in the settings and remove it with "Remove current zone".
- [ ] In a capital, run `/wildcity add`. It should refuse and tell you to use the Capitals list.
- [ ] If any capital does not trigger by map, test whether the zone-name fallback works (for example after `/reload`). Include `/wildcity debug` output in your report.

### ForeverVisuals compatibility

- [ ] Install ForeverVisuals 0.1.7 beside WildCity. Set custom grass, weather and object-detail values in ForeverVisuals (for example the Balanced preset), then note them with `/fv get groundEffectDensity`, `/fv get weatherDensity` and `/fv get lodObjectCullSize`.
- [ ] With ForeverVisuals **Protect Values off**, enter and leave a capital. Run the `/fv get` checks again. Your ForeverVisuals values must return after leaving, and the city must still lower the five WildCity values. ForeverVisuals may print that it took over values on entering and leaving; that is its message.
- [ ] With ForeverVisuals **Protect Values on**, enter a capital. ForeverVisuals may print that it re-applied values and may keep its grass, weather and object-detail values in the city. Leave the capital: your ForeverVisuals values and your WildCity values must both be correct. If you want WildCity's ground clutter to apply in full inside cities, turn Protect Values off in ForeverVisuals.
- [ ] With Protect Values on, change to a different ForeverVisuals preset inside a capital, then leave. Your newer ForeverVisuals values must stay.
- [ ] Run `/wildcity debug` while ForeverVisuals is loaded. The line `foreverVisuals loaded=true protect=...` must appear.

### Settings search and options

- [ ] Open Game Menu > Options > AddOns > WildCity (or run `/wc`). All checkboxes, sliders and buttons should show, including "Low mode in any zone", "Show normal graphics for now", "Print debug report" and "Open setup wizard". Move each slider; the game values should change at once if you are in a chosen zone.
- [ ] Click "Print debug report". The same debug lines as `/wildcity debug` should print in chat, even with chat messages off.
- [ ] Click "Open setup wizard". The Adaptive Graphics setup wizard should open. Close it.
- [ ] Turn adaptive graphics on, then click "Low mode in any zone" and "Show normal graphics for now". Each must stay empty and print that adaptive graphics is on.
- [ ] Change a slider outside a capital. The new value should apply the next time you enter.
- [ ] Check that the status line at the bottom is green in city/low mode, yellow during preview, red on a conflict, and plain otherwise.

### Conflict guard

- [ ] Install CityMode or ModoCiudad beside WildCity and enable both. On login/reload, you should see: "CityMode is also loaded. WildCity is off. Remove the old addon and reload." City mode, low mode and preview keys should not change graphics. `/wildcity debug` should show `conflict=CityMode`.
- [ ] Disable the old addon and reload. WildCity should work normally again.

### Recovery (addon off while logged out in a city)

- [ ] Log out in a capital while WildCity is active. At the character screen, turn WildCity off and log in. The lowered values stay, because no addon runs to restore them. Re-enable WildCity, log in, and leave the city once: your normal values must return. If you do not re-enable it, set your graphics profile manually.

### Adaptive Graphics (optional, off by default)

- [ ] Fresh login with adaptive mode off: nothing changes, no Adaptive window opens, no "Adaptive" chat tab is created, and `/wildcity debug` shows `adaptive enabled=false ...`.
- [ ] Tick "Use situation profiles instead of capital mode" in the WildCity settings (or run `/wildcity adaptive on`) outside a capital. Open the window with the "Open Adaptive Graphics window" button (or `/adaptive`). Check the Overview tab: hardware lines, profiles, status and drift check should show. Untick the checkbox (or run `/wildcity adaptive off`): your exact original values must return, including base quality, farclip, grass, weather and object values.
- [ ] With adaptive on, enter Stormwind. `/wildcity status` should show adaptive graphics on: Major City. Check that Spy pauses and that grass and draw distance are lower. Leave the city: the Open World profile applies and Spy resumes (adaptive mode keeps the world profile, unlike capital mode).
- [ ] Run `/wildcity debug` in adaptive mode: the line `adaptive enabled=true ... situation=... profile=... step=... standalone=false` must appear.
- [ ] Enter a dungeon, a raid and a battleground (or `/wildcity adaptive apply dungeon|raid|pvp`). Check that the matching profile applies and that Spy is running there (only Major City pauses Spy).
- [ ] In a capital with adaptive on, turn Spy back on by hand. Leave the city and return: Spy must stay on until your next city visit, then pause again.
- [ ] `/wildcity add` in a busy non-capital zone with adaptive on: the Major City profile should apply. `/wildcity remove` returns to Open World.
- [ ] Start combat (a duel or a mob), then change zone or run `/wildcity adaptive apply raid`: nothing should change during combat. The change must apply after combat ends.
- [ ] Profiles tab: change a level with `+` / `-`; press Apply. Compare tab: Live, Expected, Profile and Your original should match up with no orange drift rows (except values the client adjusted).
- [ ] Extra savings in Adaptive mode (1.2.3): with all three extra savings ticked and adaptive on, enter Stormwind. Friendly player and NPC nameplates must hide, shadows and spell effects must be at 0. Leave the city: your nameplates must come back. Untick "Hide friendly nameplates" inside the city: nameplates must come back at once. Tick it again: they must hide again.
- [ ] Adaptive live tuning (1.2.2): play in Open World for about 2 minutes. If FPS stays below the target, Adaptive should lower one whole quality level (base quality preset and settings together) and keep the step when FPS goes up. The Log tab should say "Stepped down from level X to level Y/10".
- [ ] If a lower level does not raise FPS: the Log tab should say the step was reverted and the situation looks CPU-limited. Settings must stay at the previous level, the target must drop to about 95% of the held FPS, and the Overview tab must show "CPU-limited here" and "settings are held". The level must not keep changing while you stay in that situation.
- [ ] On first load after updating from 1.2.1, `/wildcity debug` should show the new tuning active, and the Overview tab must not show an old "CPU-limited" pause from 1.2.1. Press "Reset Adaptive learning" in the Log tab: the held flag and learned target must clear, and adaptive may step again.
- [ ] If a step does raise FPS, adaptive may lower another level after sustained low FPS (up to 2 level steps per visit), and it may step back up after long headroom.
- [ ] Tune tab: save a custom value for Major City, then clear it. Benchmark tab: run a 30 s benchmark, read the result, accept a suggestion if one appears, and start a second run.
- [ ] Restore tab: press Restore originals and confirm the dialog. Your original settings from before adaptive mode must return (with Protect Values on, newer ForeverVisuals values may stay; see below).
- [ ] With ForeverVisuals Protect Values **off**, apply adaptive city profile then restore originals: grass, weather and object values must return to your ForeverVisuals values.
- [ ] With ForeverVisuals Protect Values **on**, enter a city with adaptive on: no endless fight in chat, no drift row for the protected CVars. Change to a newer ForeverVisuals preset inside the city, then turn adaptive off or press Restore originals: your newer ForeverVisuals values must stay.
- [ ] Turn adaptive off while standing in Stormwind: your original values come back, then capital mode lowers the city again and pauses Spy. Leave the city: your normal values return. `/wildcity low` and `/wildcity normal` should print that adaptive graphics is on while adaptive is enabled.
- [ ] Install the separate WoW Forever Adaptive Graphics addon beside WildCity: `/wildcity adaptive on` must refuse with a message. Remove it and reload to continue.
- [ ] Open the Log tab: the "Adaptive" chat tab is off by default. Enable it, check it appears, then close it and turn it off again. `/adaptive minimap` should show or hide the hidden minimap button.

## Benchmark

Use this to measure the gain in a crowded capital. Do it at the same spot, same time of day, same camera angle and same graphics profile, with no other addon changes.

1. Go to a busy spot in Stormwind (for example the Trade District bank), stand still and do not move the camera.
2. Run `/wildcity debug` and write down the `fps=` value. Wait 15 seconds, run it again, and take 5 samples.
3. Run `/wildcity normal` (or turn low mode/preview on) to show normal graphics. Wait 15 seconds, then take 5 samples. Run `/wildcity normal` again to return.
4. Optionally repeat with the three extra savings ticked.
5. Average each set of 5 samples.

Record:

| Field | Value |
|---|---|
| Date and time | |
| Client build and interface | |
| Location and camera | |
| Approximate players nearby | |
| Graphics preset / resolution | |
| CPU / GPU / RAM | |
| Addons loaded (especially Spy) | |
| Normal graphics average FPS | |
| City preset average FPS | |
| City + extra savings average FPS | |
| Notes | |

## Automated checks (run outside the game)

```sh
luac5.1 -p WildCity/WildCity.lua WildCity/Options.lua WildCity/AdaptiveCore.lua WildCity/AdaptiveMode.lua WildCity/AdaptiveUI.lua tests/wow_mock.lua tests/run.lua
lua5.1 tests/run.lua
```

The suite runs 35 tests against a fake game client. It also checks friendly player and NPC nameplate hiding and restoring in capital mode and Adaptive mode, and that an Adaptive whole-level step writes every setting after a client preset rewrite. It covers enter/leave restore, linked CVars rewritten by the graphics sliders, ForeverVisuals compatibility, reload in a city, combat delay, Spy handoff, optional CVars, extra zones and name fallback, migration, conflict guard, debug output, commands, key bindings (including that `Bindings.xml` is not listed in the TOC and the `WILDCITY` header is set on one binding only), options controls (checkboxes, sliders, zone buttons, low mode, normal graphics preview, debug report and setup wizard buttons), and Adaptive Graphics: on/off mode hand-off, situation profiles per zone and instance, Spy pause and handoff in Major City, combat queue, ForeverVisuals Protect Values on/off, hardware detection and profile levels, live FPS whole-level step-down, learned CPU-limit target, held level and decision logic, clearing of old 1.2.1 learning, legacy data copy, standalone-addon conflict, and the adaptive window opening while on and off.

## Known untested items

- Live WoW Forever API behavior: `C_AddOns` / `C_Map` / `GetZoneText` return values, `Settings` registration, and key binding names.
- Whether Spy (Forever) accepts `EnableSpy(false, false, true)` in the installed version and whether pausing Spy is enough to raise FPS.
- Whether each CVar name is present and takes effect at once on the installed client (including `farclip`, the adaptive CVars, the friendly nameplate CVar names, and the hidden grass/weather/object CVars).
- The FPS gain and the best default values.
- Live ForeverVisuals 0.1.7 behavior with the new linked-value restore (Protect Values on and off, and value changes made inside a city).
- Live Adaptive Graphics UI widgets (scroll frames, sliders, edit box in the wizard, minimap button position, the "Adaptive" chat tab), and how the client rewrites CVars after `graphicsQuality` changes.
- Hardware detection on real video drivers and whether the client exposes `C_VideoOptions` / `GetPhysicalScreenSize` for the scan.
- Whether Adaptive live tuning picks the right quality level and target on a live client, and the real FPS ceiling of the test PC.
