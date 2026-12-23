# WildCity

> **[Download WildCity 1.1.3 - Latest Stable](https://github.com/uncle-bone/WildCity/releases/download/v1.1.3/WildCity-1.1.3.zip)** ([release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.1.3))

**Latest stable release: WildCity 1.1.3 for World of Warcraft Forever (interface 16001, 16002).**
The package contains one install folder, `WildCity`.

WildCity is an edited copy of CityMode 1.0.0 by zeroge (diegodiaz1256, MIT).
It lowers view distance, environment detail, ground clutter, particles and draw distance in capital cities, can pause Spy (the PvP addon that lists nearby enemy players), and restores your own settings when you leave. It waits for combat to end before it changes anything.

Version 1.1.3 fixes the remaining key binding warning: the `WILDCITY` header is now set on the first binding only, so WoW registers it once. Version 1.1.2 removed `Bindings.xml` from the TOC so WoW loads it once as a key binding file. Version 1.1.1 adds compatibility with ForeverVisuals: WildCity now saves and restores the hidden grass, weather and object-detail values that the graphics sliders rewrite, and keeps newer ForeverVisuals values chosen inside a city. Version 1.1.0 added low mode anywhere, a temporary normal-graphics key, optional extra savings (friendly nameplates, shadows, spell effects), extra zones, a conflict guard for CityMode/ModoCiudad, a Spy handoff fix, `/wildcity debug`, automatic checks, and tag-driven releases.

## Downloads

Install the `WildCity` folder from the ZIP into your `Interface/AddOns` folder. Do not install the ZIP file itself.

- [WildCity 1.1.3](https://github.com/uncle-bone/WildCity/releases/download/v1.1.3/WildCity-1.1.3.zip)
- [Release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.1.3)

If you used CityMode or ModoCiudad, remove the old addon folder before you install WildCity. If both are loaded, WildCity turns itself off with a warning.

Open the settings with `/wildcity`, `/wc`, or Game Menu → Options → AddOns → **WildCity**. See [WildCity/README.md](WildCity/README.md) for the full settings, command and key binding list.

## What's new in 1.1.3

- **Key binding header fix:** the `WILDCITY` header is now set on the first binding only. WoW registers the header from each binding that has `header=`, so the second binding made the game print `Binding header WILDCITY was attempted to be loaded more than once`. Both bindings still appear under Key Bindings > WildCity.

## What was in 1.1.2

- **Key binding load fix:** removed `Bindings.xml` from `WildCity.toc`. WoW loads `Bindings.xml` automatically. Listing it in the TOC made the game parse it as normal XML and print `Unrecognized XML` warnings.

## What was in 1.1.1

- **ForeverVisuals compatibility:** WildCity now saves and restores hidden grass, weather and object-detail CVars (`groundEffectDensity`, `groundEffectDist`, `groundEffectFade`, `weatherDensity`, `lodObjectCullSize`, `lodObjectFadeScale`) that the graphics sliders rewrite. A short delayed re-check protects them from the engine and ForeverVisuals re-applying values.
- If ForeverVisuals **Protect Values** is on and you choose a newer ForeverVisuals value inside a city, WildCity keeps it on leaving.
- `/wildcity debug` now shows the ForeverVisuals load and Protect Values state.

## What was in 1.1.0

- **Low mode anywhere**: `/wildcity low [on|off]` or a key binding applies the city preset in any zone.
- **Temporary normal graphics**: `/wildcity normal [on|off]` or a key binding restores your graphics for a moment.
- **Optional extra savings**: hide friendly nameplates, lower shadows, lower spell effects (off by default).
- **Extra zones**: add or remove the current zone with `/wildcity add`, `/wildcity remove`, or the options buttons. A zone-name fallback handles missing or unknown map lookups.
- **Conflict guard**: if CityMode or ModoCiudad is loaded too, WildCity turns off, restores saved values and prints a warning.
- **Spy handoff**: if you change Spy by hand inside a city, WildCity stops controlling it.
- **Debug report**: `/wildcity debug` prints version, state, zone, Spy state and CVars for bug reports.
- Settings copied from CityMode/ModoCiudad are copied once; old saved data is kept for rollback.
- GitHub Actions: checks on every push and pull request; releases build from a tag and read the version from `WildCity.toc`.

## Commands

- `/wildcity` (`/wc`, `/citymode`, `/cm`) - open settings
- `/wildcity on` · `off` · `toggle` - automatic capital mode; `off` also clears low mode and preview
- `/wildcity status` - current state
- `/wildcity low [on|off]` - low mode in any zone (no argument = toggle)
- `/wildcity normal [on|off]` - show normal graphics for now (no argument = toggle)
- `/wildcity add` · `remove` - add or remove the current zone
- `/wildcity debug` - print data for a bug report
- `/wildcity help` - list commands

Key bindings: Game Menu → Options → Key Bindings → **WildCity**.

## Notes

- Automated checks: 24 Lua 5.1 tests pass outside the game; package ZIP tests pass.
- Live in-game behavior has **not** been tested yet. Use [TESTING.md](TESTING.md) for the manual checklist and benchmark method, and run `/wildcity debug` for bug reports.
- CityMode is MIT licensed, Copyright (c) 2026 diegodiaz1256. See [WildCity/LICENSE](WildCity/LICENSE). The original baseline ZIP is saved on the `main` history before the rename.
