# WildCity

> **[Download WildCity 1.0.0 - Latest Stable](https://github.com/uncle-bone/WildCity/releases/download/v1.0.0/WildCity-1.0.0.zip)** ([release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.0.0))

**Latest stable release: WildCity 1.0.0 for World of Warcraft Forever (interface 16001).**
The package contains one install folder, `WildCity`.

WildCity is an edited copy of CityMode 1.0.0 by zeroge (diegodiaz1256, MIT). It raises FPS in capital cities.

In capitals the game is limited by its main CPU thread (lots of players and objects), not by the graphics card. WildCity, while you are in a capital:

- lowers view distance, environment detail, ground clutter, particles and draw distance (farclip) to values you choose;
- pauses **Spy** (optional), which processes every player it sees;
- restores exactly your own settings when you leave, even after a `/reload` or logout inside the city.

Nothing changes during combat: it waits until combat ends.

## What's new in 1.0.0

- Renamed the addon from CityMode to WildCity: folder, `.toc`, options panel, saved settings and chat prefix.
- New commands `/wildcity` and `/wc`. The old `/citymode` and `/cm` commands still work.
- One-time copy of settings from CityMode (`CityModeDB`) and the old ModoCiudad addon (`ModoCiudadDB`) to `WildCityDB`.
- Addon now uses its own path in the WildCity repository.

## Settings

Game Menu → Options → AddOns → **WildCity**, or `/wildcity`:

- Enabled · Pause Spy in capitals · Chat messages
- City values: view distance, environment detail, ground clutter, particles, draw distance
- Which capitals trigger it (Stormwind, Ironforge, Darnassus, Orgrimmar, Thunder Bluff, Undercity)

Changes apply immediately if you are in a capital. Tip: change your normal graphics settings outside capitals (inside, WildCity puts back the values it saved on entry).

## Commands

| Command | |
|---|---|
| `/wildcity` (`/wc`, `/citymode`, `/cm`) | open settings |
| `/wildcity toggle` · `on` · `off` | enable / disable |
| `/wildcity status` | current state |

## Install

Install the `WildCity` folder from the ZIP into `_forever_\Interface\AddOns`. Do not install the ZIP file itself. A new addon folder needs a full game restart the first time.

If you used CityMode or ModoCiudad, remove the old addon folder before you install WildCity. Do not run CityMode and WildCity together.

- [WildCity 1.0.0](https://github.com/uncle-bone/WildCity/releases/download/v1.0.0/WildCity-1.0.0.zip)
- [Release notes](https://github.com/uncle-bone/WildCity/releases/tag/v1.0.0)

## License

MIT. WildCity is an edited copy of CityMode 1.0.0, Copyright (c) 2026 diegodiaz1256. See `LICENSE`.
