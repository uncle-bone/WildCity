# WildCity

> **[Download WildCity 1.1.3 - Latest Stable](https://github.com/uncle-bone/WildCity/releases/download/v1.1.3/WildCity-1.1.3.zip)** ([release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.1.3))

**Latest stable release: WildCity 1.1.3 for World of Warcraft Forever (interface 16001, 16002).**
The package contains one install folder, `WildCity`.

WildCity is an edited copy of CityMode 1.0.0 by zeroge (diegodiaz1256, MIT). It raises FPS in capital cities.

In capitals the game is limited by its main CPU thread (lots of players and objects), not by the graphics card. WildCity:

- lowers view distance, environment detail, ground clutter, particles and draw distance (farclip) to values you choose;
- optionally hides friendly nameplates and lowers shadows and spell effects;
- pauses **Spy** (optional), the PvP addon that lists nearby enemy players;
- restores exactly your own settings when you leave, even after a `/reload` or logout inside the city;
- works in any extra zone you add, and has a manual **low mode** for any place (raids, world bosses, crowded events);
- lets you show your normal graphics for a moment with a key, then go back to low settings.

Nothing changes during combat: it waits until combat ends.

## What's new in 1.1.3

- **Key binding header fix:** the `WILDCITY` header is now set on the first binding only. WoW registers the header from each binding that has `header=`. The second binding caused `Binding header WILDCITY was attempted to be loaded more than once`. Both WildCity key bindings still appear under Key Bindings > WildCity.

## What was in 1.1.2

- **Key binding load fix:** `Bindings.xml` is no longer listed in `WildCity.toc`. WoW loads this file automatically. Listing it made the game parse it as normal XML and print `Unrecognized XML` warnings.

## What was in 1.1.1

- **ForeverVisuals compatibility:** the game's graphics sliders also rewrite hidden grass, weather and object-detail values (`groundEffectDensity`, `groundEffectDist`, `groundEffectFade`, `weatherDensity`, `lodObjectCullSize`, `lodObjectFadeScale`). WildCity now saves and restores these too, with a short delayed re-check, so a city visit no longer wipes or fights ForeverVisuals values.
- If ForeverVisuals **Protect Values** is on and you choose a newer ForeverVisuals value inside a city, WildCity keeps that newer value when you leave.
- `/wildcity debug` now shows the ForeverVisuals load and Protect Values state.

## What was in 1.1.0

- **Low mode anywhere**: `/wildcity low [on|off]` or the key binding applies the city preset in any zone and restores when turned off.
- **Temporary normal graphics**: `/wildcity normal [on|off]` or the key binding shows your normal graphics for a screenshot or a look around. Press again to return.
- Two key bindings under Game Menu > Options > Key Bindings > **WildCity**.
- **Extra savings (optional)**: hide friendly nameplates, lower shadows, lower spell effects. All are off by default.
- **Extra zones**: add or remove the current zone with `/wildcity add`, `/wildcity remove`, or the buttons in the settings.
- Zone-name fallback detection if the game map lookup returns nothing or an unknown map ID.
- **Conflict guard**: if CityMode or ModoCiudad is loaded beside WildCity, WildCity turns off, restores any saved values, and prints a warning.
- Spy pause now respects manual Spy changes inside a city. If you turn Spy on or off by hand, WildCity lets go and does not change Spy when you leave.
- New `/wildcity debug` (state for bug reports) and `/wildcity help` commands.
- Settings copied from CityMode or ModoCiudad are now a one-time copy, and the old saved data is kept for rollback.
- Automatic checks on every push/pull request, and tag-driven releases built from the version in `WildCity.toc`.

## What was in 1.0.0

- Renamed the addon from CityMode to WildCity: folder, `.toc`, options panel, saved settings and chat prefix.
- New commands `/wildcity` and `/wc`. The old `/citymode` and `/cm` commands still work.
- One-time copy of settings from CityMode (`CityModeDB`) and the old ModoCiudad addon (`ModoCiudadDB`) to `WildCityDB`.

## Settings

Game Menu → Options → AddOns → **WildCity**, or `/wildcity`:

- Enabled · Pause Spy in capitals · Chat messages
- City values: view distance, environment detail, ground clutter, particles, draw distance
- Capitals: Stormwind, Ironforge, Darnassus, Orgrimmar, Thunder Bluff, Undercity
- Extra savings (optional): Hide friendly nameplates · Lower shadows · Lower spell effects
- Extra zones: Add current zone · Remove current zone, plus the list of added zones

Changes apply immediately if you are in a chosen zone or in low mode. Tip: change your normal graphics settings outside capitals (inside, WildCity puts back the values it saved on entry).

## Commands

| Command | |
|---|---|
| `/wildcity` (`/wc`, `/citymode`, `/cm`) | open settings |
| `/wildcity on` · `off` · `toggle` | automatic capital mode on / off; `off` also clears low mode and preview |
| `/wildcity status` | current state |
| `/wildcity low [on\|off]` | low mode in any zone (no argument = toggle) |
| `/wildcity normal [on\|off]` | show normal graphics for now (no argument = toggle) |
| `/wildcity add` · `remove` | add / remove the current zone as an extra trigger |
| `/wildcity debug` | print version, state, zone, Spy state and CVar values for a bug report |
| `/wildcity help` | list commands |

## Key bindings

Game Menu → Options → Key Bindings → **WildCity**:

- WildCity: toggle low mode anywhere
- WildCity: show normal graphics for a moment

## Spy behavior

WildCity pauses Spy only if Spy is on when the low preset starts. It resumes Spy when the preset ends only if WildCity paused it and Spy is still off. If you turn Spy on or off by hand inside a city, WildCity stops controlling Spy and leaves it as you set it.

## ForeverVisuals compatibility

ForeverVisuals sets hidden grass, weather and object-detail values that the game's Ground Clutter, Particle Density, View Distance and Environment Detail sliders overwrite. WildCity saves those hidden values before lowering the sliders and puts them back when you leave (even if ForeverVisuals Protect Values is off and ForeverVisuals took over the city values while you were inside).

If ForeverVisuals **Protect Values** is on, ForeverVisuals re-applies its grass, weather and object-detail values shortly after you enter a city. That may add a ForeverVisuals chat line and keeps those values at your ForeverVisuals choice while you are in the city. Turn Protect Values off in ForeverVisuals if you want WildCity's ground clutter and particle reduction to apply in full. Your ForeverVisuals values still come back when you leave.

## If the addon is turned off while logged out in a city

WildCity restores your values when it runs. If you log out in a city, turn WildCity off at the character screen, and log in, no addon code runs to put the values back. Re-enable WildCity, log in and leave the city once, or set your graphics profile again. This is the only case where a restore can be missed.

## Install

Install the `WildCity` folder from the ZIP into `_forever_\Interface\AddOns`. Do not install the ZIP file itself. A new addon folder needs a full game restart the first time.

If you used CityMode or ModoCiudad, remove the old addon folder before you install WildCity. If both are loaded, WildCity now turns itself off with a warning, but the old settings screen and both addons should not be used together.

- [WildCity 1.1.3](https://github.com/uncle-bone/WildCity/releases/download/v1.1.3/WildCity-1.1.3.zip)
- [Release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.1.3)

## Tests

Lua 5.1 tests run with `lua5.1 tests/run.lua`. Live in-game behavior has not been tested yet; see [TESTING.md](../TESTING.md) for the manual checklist and benchmark method.

## License

MIT. WildCity is an edited copy of CityMode 1.0.0, Copyright (c) 2026 diegodiaz1256. See `LICENSE`.
