# WildCity

> **[Download WildCity 1.2.3 - Latest Stable](https://github.com/uncle-bone/WildCity/releases/download/v1.2.3/WildCity-1.2.3.zip)** ([release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.2.3))

**Latest stable release: WildCity 1.2.3 for World of Warcraft Forever (interface 16001, 16002).**
The package contains one install folder, `WildCity`.

WildCity is an edited copy of CityMode 1.0.0 by zeroge (diegodiaz1256, MIT). It raises FPS in capital cities.

In capitals the game is limited by its main CPU thread (lots of players and objects), not by the graphics card. WildCity:

- lowers view distance, environment detail, ground clutter, particles and draw distance (farclip) to values you choose;
- optionally hides friendly player and NPC nameplates and lowers shadows and spell effects;
- pauses **Spy** (optional), the PvP addon that lists nearby enemy players;
- restores exactly your own settings when you leave, even after a `/reload` or logout inside the city;
- works in any extra zone you add, and has a manual **low mode** for any place (raids, world bosses, crowded events);
- lets you show your normal graphics for a moment with a key, then go back to low settings.

Nothing changes during combat: it waits until combat ends.

Version 1.2.3 fixes friendly nameplates and Adaptive Graphics: friendly player and NPC nameplates now hide together in both modes, the extra savings (nameplates, shadows, spell effects) work in Adaptive mode too, and Adaptive level steps write every setting of the new level. Version 1.2.2 fixed Adaptive Graphics live tuning: it steps whole quality levels and learns the FPS your PC can hold. Version 1.2.1 added clickable controls to the WildCity settings panel. Version 1.2.0 added **optional Adaptive Graphics**, merged from WoW Forever Adaptive Graphics 1.0.4 with the author's permission. It is off by default.

## What's new in 1.2.3

- **Friendly nameplates hide all the way:** "Hide friendly nameplates" now hides friendly player nameplates, friendly NPC nameplates and the old-CVar name. No more half-hidden names. Your own values return when you leave the city.
- **Extra savings in Adaptive mode:** "Hide friendly nameplates", "Lower shadows" and "Lower spell effects" also work in the Adaptive Major City situation at every level. Nameplates come back outside cities.
- **Complete Adaptive steps:** each whole-level step now writes the full level, so the game's preset rewrite cannot leave half the settings at the old values.
- **Clean Adaptive start:** saved capital-mode values are put back before Adaptive starts.

## What's new in 1.2.2

- **Whole-level tuning:** Adaptive lowers or raises one full quality level at a time, including the base quality preset. It no longer changes five separate setting groups by one notch each.
- **Learned FPS target:** when a lower level does not raise FPS, the step is reverted and the target for that situation is lowered to 95% of the FPS your PC holds. A PC that holds 58 FPS gets a 55 FPS target instead of chasing 63 FPS.
- **Stable settings:** while a situation is CPU-limited, Adaptive holds its current level instead of lowering and raising the same settings again. "Reset Adaptive learning" (or `/adaptive live reset`) clears the flags and targets so it can try again.
- **Clean update:** CPU-limited flags and targets saved by 1.2.1 are cleared once on update.
- **Clearer status:** Overview, Profiles and Compare show the current level, the learned target and why settings are held.

## What was in 1.2.1

- **Clickable settings:** the WildCity settings panel now has a "Low mode in any zone" checkbox, a "Show normal graphics for now" checkbox, a "Print debug report" button and an "Open setup wizard" button. You no longer need `/wildcity low`, `/wildcity normal`, `/wildcity debug` or `/wildcity adaptive wizard`. The slash commands still work.
- **Clearer hint:** the panel footer now points to the panel controls and `/wildcity help` instead of listing individual commands.

## What was in 1.2.0

### Adaptive Graphics (optional, off by default)

Tick **Use situation profiles instead of capital mode** in the WildCity settings, or run `/wildcity adaptive on`.

- **Hardware scan:** reads your graphics card, video memory, screen size and original quality, and builds six situation profiles: Open World, Major City, Dungeon / M+, Raid, PvP / Battleground and Screenshot / Max.
- **Auto-switching:** applies the profile for your situation when you change zone or enter an instance. Never in combat; a queued change waits until combat ends.
- **Live FPS fine-tuning:** after sustained low FPS, lowers one whole quality level; after sustained headroom, raises one level back, never above the profile. If a step does not raise FPS, it is reverted, the situation is marked CPU-limited, settings are held, and its FPS target is lowered to what the PC can hold.
- **Window:** `/adaptive`, `/adgfx`, the Options button, or right-click the minimap button (hidden by default; `/adaptive minimap`). Tabs: Overview, Profiles, Tune, Compare, Benchmark, Restore, Effective values, Log. The setup wizard opens from the window or `/adaptive wizard`.
- **Benchmark:** measures average FPS, 1% low and frame times, then suggests a one-step profile change.
- **Restore originals / snapshots:** puts back the values captured before adaptive mode changed anything.

Adaptive mode and capital mode never run together. Turning adaptive on first restores capital mode's saved values. Turning adaptive off restores your original settings, then capital mode takes over if you are in a capital.

### Changes made to the Adaptive Graphics code

- CVar access falls back to the global `GetCVar` / `SetCVar` / `GetCVarDefault` when `C_CVar` is absent.
- **ForeverVisuals:** saves and restores the hidden grass, weather and object-detail CVars that the graphics sliders rewrite (`groundEffectDensity`, `groundEffectDist`, `groundEffectFade`, `weatherDensity`, `lodObjectCullSize`, `lodObjectFadeScale`), with a 0.7 s delayed re-check after restoring. With **Protect Values** on, those CVars are left to ForeverVisuals: they are not written, verified, or counted as drift, and a newer ForeverVisuals value chosen inside a city is kept on restore.
- **Spy:** pauses Spy in Major City with the same ownership rules as capital mode. Changing Spy by hand inside a city releases ownership until the next visit.
- **WildCity zones:** Major City uses WildCity's capitals (including disabled capitals) and extra zones, so `/wildcity add` and `/wildcity remove` work in adaptive mode.
- **Draw distance:** `farclip` is added to the managed CVars and the quality ladder.
- **Combat:** manual applies queue until combat ends; fine-tune steps never run in combat.
- **Conflict guard:** adaptive mode will not start beside the separate WoW Forever Adaptive Graphics addon, CityMode or ModoCiudad.
- **One saved file:** adaptive settings live in `WildCityDB.adaptive`. Settings from a separate WoW Forever Adaptive Graphics install (`WFAdaptiveGraphicsDB`) are copied once and the old data is kept.
- **Quiet by default:** when adaptive mode is off, nothing writes CVars at login. The "Adaptive" chat tab is off by default, the minimap button is hidden by default, and the wizard does not open by itself.
- **Restore originals** writes the original values back at once with the side-effect handling above; snapshot restore uses the profile apply/verify pipeline.
- **FPS source** uses `GetFramerate`, with `GetFPS` as a fallback.
- **`/wildcity debug`** adds adaptive state, situation, profile level, fine-tune step and standalone-addon state.

## What was in 1.1.3

- **Key binding header fix:** the `WILDCITY` header is now set on the first binding only. Both WildCity key bindings still appear under Key Bindings > WildCity.

## What was in 1.1.2

- **Key binding load fix:** `Bindings.xml` is no longer listed in `WildCity.toc`.

## What was in 1.1.1

- **ForeverVisuals compatibility:** WildCity saves and restores hidden grass, weather and object-detail values that the graphics sliders overwrite, with a short delayed re-check. If ForeverVisuals **Protect Values** is on and you choose a newer ForeverVisuals value inside a city, WildCity keeps it when you leave.

## What was in 1.1.0

- Low mode anywhere, temporary normal graphics, two key bindings, optional extra savings, extra zones, zone-name fallback, conflict guard, Spy handoff, `/wildcity debug` and `/wildcity help`, one-time settings copy, automatic checks and tag-driven releases.

## What was in 1.0.0

- Renamed the addon from CityMode to WildCity: folder, `.toc`, options panel, saved settings and chat prefix.
- New commands `/wildcity` and `/wc`. The old `/citymode` and `/cm` commands still work.
- One-time copy of settings from CityMode (`CityModeDB`) and ModoCiudad (`ModoCiudadDB`) to `WildCityDB`.

## Settings

Game Menu → Options → AddOns → **WildCity**, or `/wildcity`:

- Enabled · Pause Spy in capitals · Chat messages
- Low mode in any zone · Show normal graphics for now
- City values: view distance, environment detail, ground clutter, particles, draw distance
- Capitals: Stormwind, Ironforge, Darnassus, Orgrimmar, Thunder Bluff, Undercity
- Extra savings (optional): Hide friendly nameplates (players and NPCs) · Lower shadows · Lower spell effects
- Extra zones: Add current zone · Remove current zone, plus the list of added zones
- Print debug report
- **Adaptive graphics (optional):** Use situation profiles instead of capital mode · Open Adaptive Graphics window · Open setup wizard

Changes apply immediately if you are in a chosen zone or in low mode. Tip: change your normal graphics settings outside capitals (inside, WildCity puts back the values it saved on entry).

## Commands

Every main action is clickable in the WildCity settings panel. The commands below are still available.

| Command | |
|---|---|
| `/wildcity` (`/wc`, `/citymode`, `/cm`) | open settings |
| `/wildcity on` · `off` · `toggle` | automatic capital mode on / off (not available while adaptive graphics is on) |
| `/wildcity status` | current state |
| `/wildcity low [on\|off]` | low mode in any zone (no argument = toggle; not available while adaptive graphics is on) |
| `/wildcity normal [on\|off]` | show normal graphics for now (no argument = toggle; not available while adaptive graphics is on) |
| `/wildcity add` · `remove` | add / remove the current zone as an extra trigger |
| `/wildcity adaptive on` · `off` | turn Adaptive Graphics on or off |
| `/wildcity adaptive window` | open the Adaptive Graphics window |
| `/wildcity adaptive bench [seconds]` | run the benchmark |
| `/wildcity adaptive apply [situation]` | apply a situation profile now (world, city, dungeon, raid, pvp, screenshot) |
| `/wildcity adaptive restore` | restore your original settings |
| `/wildcity adaptive wizard` | open the setup wizard |
| `/wildcity adaptive live [on\|off\|reset]` | toggle live FPS fine-tuning or reset CPU-limited learning and learned FPS targets |
| `/wildcity adaptive auto [on\|off]` | toggle auto-switching |
| `/wildcity debug` | print version, state, zone, Spy state, adaptive state and CVar values for a bug report |
| `/wildcity help` | list commands |

`/adaptive` (`/adgfx`) is the same as `/wildcity adaptive window` and also takes all subcommands above. `/wildcity adaptive notices [off|summary|verbose]`, `logtab [on|off]` and `minimap` are also available.

## Key bindings

Game Menu → Options → Key Bindings → **WildCity**:

- WildCity: toggle low mode anywhere
- WildCity: show normal graphics for a moment

## Spy behavior

WildCity pauses Spy only if Spy is on when the low preset (capital mode) or the Major City profile (adaptive mode) starts. It resumes Spy when that preset ends only if WildCity paused it and Spy is still off. If you turn Spy on or off by hand inside a city, WildCity stops controlling Spy and leaves it as you set it (adaptive mode waits until your next city visit).

## ForeverVisuals compatibility

ForeverVisuals sets hidden grass, weather and object-detail values that the game's Ground Clutter, Particle Density, View Distance and Environment Detail sliders overwrite. Both capital mode and adaptive mode save/restore those hidden values and put them back when the city preset ends (even if ForeverVisuals Protect Values is off and ForeverVisuals took over the city values while you were inside), with a 0.7 s delayed re-check.

If ForeverVisuals **Protect Values** is on, ForeverVisuals re-applies its grass, weather and object-detail values shortly after a graphics change. Capital mode still lowers the main values; adaptive mode leaves those protected CVars entirely to ForeverVisuals (no fight and no false drift report). Turn Protect Values off in ForeverVisuals if you want ground clutter and particle reduction to apply in full. Your ForeverVisuals values still come back when you leave or restore.

## If the addon is turned off while logged out in a city

WildCity restores your values when it runs. If you log out in a city, turn WildCity off at the character screen, and log in, no addon code runs to put the values back. Re-enable WildCity, log in and leave the city once, or set your graphics profile again. This is the only case where a restore can be missed.

## Install

Install the `WildCity` folder from the ZIP into `_forever_\Interface\AddOns`. Do not install the ZIP file itself. A new addon folder needs a full game restart the first time.

If you used CityMode or ModoCiudad, remove the old addon folder before you install WildCity. If both are loaded, WildCity turns itself off with a warning. If the separate **WoW Forever Adaptive Graphics** addon is installed, remove it before you turn on WildCity's adaptive mode (WildCity refuses to start adaptive mode beside it).

- [WildCity 1.2.3](https://github.com/uncle-bone/WildCity/releases/download/v1.2.3/WildCity-1.2.3.zip)
- [Release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.2.3)

## Tests

Lua 5.1 tests run with `lua5.1 tests/run.lua`. Live in-game behavior has not been tested yet; see [TESTING.md](../TESTING.md) for the manual checklist and benchmark method.

## License

MIT. WildCity is an edited copy of CityMode 1.0.0, Copyright (c) 2026 diegodiaz1256. See `LICENSE`.

Adaptive Graphics code is merged from **WoW Forever Adaptive Graphics 1.0.4** and used with the author's permission.
