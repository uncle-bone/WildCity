# WildCity

> **[Download WildCity 1.2.3 - Latest Stable](https://github.com/uncle-bone/WildCity/releases/download/v1.2.3/WildCity-1.2.3.zip)** ([release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.2.3))

**Latest stable release: WildCity 1.2.3 for World of Warcraft Forever (interface 16001, 16002).**
The package contains one install folder, `WildCity`.

WildCity is an edited copy of CityMode 1.0.0 by zeroge (diegodiaz1256, MIT).
It lowers view distance, environment detail, ground clutter, particles and draw distance in capital cities, can pause Spy (the PvP addon that lists nearby enemy players), and restores your own settings when you leave. It waits for combat to end before it changes anything.

Outside the chosen zones (capitals, added extra zones and low mode), capital mode changes nothing. Your normal settings stay as they are.

Version 1.2.3 makes friendly nameplates hide cleanly (players and NPCs together) in both modes, makes the optional extra savings work in Adaptive mode too, and fixes Adaptive level steps so every setting of the new level is written.

Version 1.2.2 fixed Adaptive Graphics live tuning: it steps whole quality levels and learns the FPS your PC can hold. Version 1.2.1 made every main setting clickable in the WildCity settings panel.

Version 1.2.0 added **optional Adaptive Graphics**, merged from WoW Forever Adaptive Graphics 1.0.4 with the author's permission. It is **off by default**: capital mode works exactly as before until you tick "Use situation profiles instead of capital mode" in the WildCity settings, or run `/wildcity adaptive on`.

## Downloads

Install the `WildCity` folder from the ZIP into your `Interface/AddOns` folder. Do not install the ZIP file itself.

- [WildCity 1.2.3](https://github.com/uncle-bone/WildCity/releases/download/v1.2.3/WildCity-1.2.3.zip)
- [Release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.2.3)

If you used CityMode or ModoCiudad, remove the old addon folder before you install WildCity. If both are loaded, WildCity turns itself off with a warning. If the separate WoW Forever Adaptive Graphics addon is loaded, WildCity's adaptive mode stays off until you remove it.

Open the settings with `/wildcity`, `/wc`, or Game Menu → Options → AddOns → **WildCity**. See [WildCity/README.md](WildCity/README.md) for the full settings, command and key binding list.

## What's new in 1.2.3

- **Friendly nameplates hide all the way:** the "Hide friendly nameplates" option now hides friendly player nameplates, friendly NPC nameplates and the old-CVar name, so you no longer see half the names hidden and half still showing. Your own values come back when you leave the city.
- **Extra savings work in Adaptive mode:** "Hide friendly nameplates", "Lower shadows" and "Lower spell effects" now also apply in the Major City situation of Adaptive Graphics. They stay in force at every Adaptive level and turn off again outside the city.
- **Whole-level steps write every setting:** an Adaptive step now writes the complete new level, not only the settings that changed. The game rewrites several sliders when the base preset changes, so before this half the settings could stay at the preset's values.
- **Clean start for Adaptive:** saved city values left over from capital mode are put back before Adaptive takes over and before the original snapshot is read.
- **Tests:** 35 automated tests, including friendly nameplate hide/restore in both modes and whole-level step writes.

## What's new in 1.2.2

- **Adaptive mode now changes whole quality levels**: one step down lowers the base quality preset and every managed setting together. A step that raised FPS before is kept. The old tuning changed only five separate groups of settings and could report "CPU-limited" after one noisy try.
- **Realistic FPS target**: when a lower level does not raise FPS, the step is reverted and the target for that situation is lowered to 95% of the FPS your PC holds. For example, a PC that holds 58 FPS gets a 55 FPS target instead of chasing 63 FPS forever.
- **No more flapping**: while a situation is CPU-limited, adaptive holds its current level. It does not keep lowering and raising the same settings. Use "Reset Adaptive learning" (or `/adaptive live reset`) to try again.
- **Old learning is cleared once**: the CPU-limited flags and targets saved by 1.2.1 are cleared on update so the new tuning starts clean.
- **Clearer status**: the Overview tab, Profiles tab and Compare tab show the level, the learned target and why settings are held.

## What's new in 1.2.1

- **Clickable settings in the WildCity settings panel**: "Low mode in any zone" checkbox, "Show normal graphics for now" checkbox, "Print debug report" button and "Open setup wizard" button. These replace the need for `/wildcity low`, `/wildcity normal`, `/wildcity debug` and `/wildcity adaptive wizard`. The slash commands still work.
- **Clearer hint**: the panel footer now points to the panel controls and `/wildcity help` instead of listing individual commands.

## What was in 1.2.0

### Optional Adaptive Graphics (off by default)

- **Hardware scan and six situation profiles**: Open World, Major City, Dungeon / M+, Raid, PvP / Battleground and Screenshot / Max. Each profile is built from your graphics card, screen size and memory, and is set as high as your hardware allows.
- **Automatic switching** when you change zone or enter an instance. Changes never run during combat; a pending change waits until combat ends.
- **Live FPS fine-tuning**: one whole quality level down after sustained low FPS, one level back up after sustained headroom, never above the profile. A step that does not help is reverted, settings are held, and that situation's FPS target is lowered to what the PC can hold.
- **Window** (`/adaptive`, `/adgfx`, or the Options button): Overview, Profiles, Tune, Compare, Benchmark, Restore, Effective values and Log tabs. A setup wizard opens on demand.
- **Settings and commands**: `/wildcity adaptive on | off | window`, plus `/wildcity adaptive bench [seconds] | apply [situation] | restore | wizard | live [on|off|reset] | auto [on|off] | minimap`.

### Changes made to the Adaptive Graphics code so it works better inside WildCity

- **CVar access**: falls back to the global `GetCVar` / `SetCVar` / `GetCVarDefault` when the `C_CVar` table is absent, so it works on clients that expose only the global functions.
- **ForeverVisuals compatibility**: saves and restores the hidden grass, weather and object-detail CVars (`groundEffectDensity`, `groundEffectDist`, `groundEffectFade`, `weatherDensity`, `lodObjectCullSize`, `lodObjectFadeScale`) that the graphics sliders rewrite, with a 0.7 s delayed re-check after restoring. When ForeverVisuals **Protect Values** is on, those CVars are left to ForeverVisuals: the addon does not write or verify them, does not report drift for them, and keeps a newer ForeverVisuals value chosen inside a city when you restore.
- **Spy**: pauses Spy in the Major City situation with the same ownership rules as capital mode. If you turn Spy on or off by hand inside a city, WildCity lets go until the next visit.
- **WildCity zone list**: Major City uses WildCity's capitals, disabled capitals and extra zones. `/wildcity add` and `/wildcity remove` work in adaptive mode too.
- **Draw distance**: adds `farclip` to the managed CVars and the quality ladder, so adaptive profiles also lower and restore draw distance like capital mode.
- **Combat**: manual applies are queued until combat ends, and fine-tune steps never run in combat.
- **Mode hand-off**: capital mode and adaptive mode never run together. Turning adaptive on first restores capital mode's saved values. Turning it off restores your original settings, then lets capital mode take over if you are in a capital.
- **Conflict guard**: refuses to start beside the separate WoW Forever Adaptive Graphics addon, beside CityMode or ModoCiudad, or while those old addons are loaded.
- **One saved file**: adaptive settings live inside `WildCityDB.adaptive` (new SavedVariables need no extra file). Settings from a separate WoW Forever Adaptive Graphics install (`WFAdaptiveGraphicsDB`) are copied once, and the old data is kept.
- **Quiet start-up**: when adaptive mode is off, nothing runs at login and no CVars change. The "Adaptive" chat tab is off by default, the minimap button is hidden by default, and the setup wizard opens only when you ask for it.
- **Restore originals** now writes your original values back at once, with the side-effect handling above. Snapshot restore uses the same two-phase apply and verify pipeline as profiles.
- **FPS source**: uses `GetFramerate`, with `GetFPS` as a fallback.
- **`/wildcity debug`** now shows adaptive state, current situation, active profile level, fine-tune step and whether the separate addon is loaded.

## What was in 1.1.3

- **Key binding header fix:** the `WILDCITY` header is now set on the first binding only. Both bindings still appear under Key Bindings > WildCity.

## What was in 1.1.2

- **Key binding load fix:** removed `Bindings.xml` from `WildCity.toc`. WoW loads `Bindings.xml` automatically.

## What was in 1.1.1

- **ForeverVisuals compatibility:** WildCity saves and restores the hidden grass, weather and object-detail CVars that the graphics sliders rewrite, with a short delayed re-check. If ForeverVisuals **Protect Values** is on and you choose a newer ForeverVisuals value inside a city, WildCity keeps it on leaving. `/wildcity debug` shows the ForeverVisuals load and Protect Values state.

## What was in 1.1.0

- Low mode anywhere, temporary normal graphics, optional extra savings (friendly nameplates, shadows, spell effects), extra zones, conflict guard for CityMode/ModoCiudad, Spy handoff fix, `/wildcity debug`, automatic checks, and tag-driven releases.

## Commands

Every main action is clickable in the WildCity settings panel. The commands below are still available.

- `/wildcity` (`/wc`, `/citymode`, `/cm`) - open settings
- `/wildcity on` · `off` · `toggle` - automatic capital mode (not available while adaptive graphics is on)
- `/wildcity status` - current state
- `/wildcity low [on|off]` - low mode in any zone (no argument = toggle)
- `/wildcity normal [on|off]` - show normal graphics for now (no argument = toggle)
- `/wildcity add` · `remove` - add or remove the current zone
- `/wildcity adaptive on | off | window` - turn Adaptive Graphics on or off, or open its window
- `/wildcity adaptive bench [seconds] | apply [situation] | restore | wizard` - adaptive tools
- `/wildcity debug` - print data for a bug report
- `/wildcity help` - list commands

`/adaptive` (`/adgfx`) opens the Adaptive Graphics window and takes the rest of the adaptive subcommands.

Key bindings: Game Menu → Options → Key Bindings → **WildCity**.

## Notes

- Automated checks: 33 Lua 5.1 tests pass outside the game; package ZIP tests pass.
- Live in-game behavior has **not** been tested yet. Use [TESTING.md](TESTING.md) for the manual checklist and benchmark method, and run `/wildcity debug` for bug reports.
- CityMode is MIT licensed, Copyright (c) 2026 diegodiaz1256. See [WildCity/LICENSE](WildCity/LICENSE).
- Adaptive Graphics code is merged from **WoW Forever Adaptive Graphics 1.0.4** and used with the author's permission. WildCity's changes to that code are listed above.
