# WildCity

> **[Download WildCity 1.0.0 - Latest Stable](https://github.com/uncle-bone/WildCity/releases/download/v1.0.0/WildCity-1.0.0.zip)** ([release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.0.0))

**Latest stable release: WildCity 1.0.0 for World of Warcraft Forever (interface 16001).**
The package contains one install folder, `WildCity`.

WildCity is an edited copy of CityMode 1.0.0 by zeroge (diegodiaz1256, MIT).
It lowers view distance, environment detail, ground clutter, particles and draw distance in capital cities, can pause Spy, and restores your own settings when you leave. It waits for combat to end before it changes anything.

## Downloads

Install the `WildCity` folder from the ZIP into your `Interface/AddOns` folder. Do not install the ZIP file itself.

- [WildCity 1.0.0](https://github.com/uncle-bone/WildCity/releases/download/v1.0.0/WildCity-1.0.0.zip)

If you used CityMode or ModoCiudad, remove the old addon folder before you install WildCity. Do not run CityMode and WildCity together.

Open the settings with `/wildcity`, `/wc`, or Game Menu → Options → AddOns → **WildCity**.

## What's new in 1.0.0

- Renamed the addon from CityMode to WildCity: folder, `.toc`, options panel, saved settings and chat prefix.
- New commands `/wildcity` and `/wc`. The old `/citymode` and `/cm` commands still work.
- One-time copy of settings from CityMode (`CityModeDB`) and the old ModoCiudad addon (`ModoCiudadDB`) to `WildCityDB`.
- Source files are now in the `WildCity` folder in this repository.

## Commands

- `/wildcity` (`/wc`, `/citymode`, `/cm`) - open settings
- `/wildcity toggle` · `on` · `off` - enable or disable
- `/wildcity status` - current state

## Notes

- Lua 5.1 syntax checks passed for `WildCity.lua` and `Options.lua`.
- Live in-game behavior was not tested.
- CityMode is MIT licensed, Copyright (c) 2026 diegodiaz1256. See `WildCity/LICENSE`. The original baseline ZIP is saved on the `main` history before the rename.
