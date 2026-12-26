# WildFPS

> **[Download WildFPS 3.0.3 - Latest Stable](https://github.com/uncle-bone/WildFPS/releases/download/v3.0.3/WildFPS-3.0.3.zip)** ([release notes](https://github.com/uncle-bone/WildFPS/releases/tag/v3.0.3))

**Latest stable release: WildFPS 3.0.3 for World of Warcraft Forever (interface 16001, 16002).**
The package contains one install folder, `WildFPS`.

WildFPS is built on **Forever Smart Graphics 1.1.1** and includes the stutter monitoring of **StutterAlert 1.2.4** as one addon. Both are used with the authors' permission. There is one addon, one window, one settings table and one icon. You do not run StutterAlert beside WildFPS.

## Features

- **Smart graphics profiles:** Graphics: Overview, Profiles, Locations and Smart mode. Each place uses its own profile, or one profile everywhere. Presets run from FPS to Ultra.
- **Smart mode:** Starts from the place's profile and holds your target FPS. It learns each zone, lowers or raises settings as needed, and never changes settings in combat.
- **Find my best settings:** Measures what each setting costs on this computer and builds a profile for your target FPS.
- **Restore:** Puts back the graphics settings you had before WildFPS.
- **Built-in performance monitor:** Watches frame times and addon cost. It records stutters, names the addon likely behind them, watches Lua errors and blocked actions, and gives advice. You can monitor it on the new **Performance** page.
- **FPS and latency on the minimap:** A small readout shows FPS and world latency. Each number has its own color: green when it is fine, red when it is not. FPS is fine at 60 or more, or at your target when your target is under 60. Latency is fine at 100 ms or less. Hover it for monitor status, Lua errors, recent hitches and top stutter sources. Drag it to move it. Click it to open the Performance page. Small alert pop-ups appear near it.
- **City detection fix:** Capital cities such as Stormwind City are now recognised even when the game's map record is not marked as a city.

## Downloads

Install the `WildFPS` folder from the ZIP into your `Interface/AddOns` folder. Do not install the ZIP file itself.

- [WildFPS 3.0.3](https://github.com/uncle-bone/WildFPS/releases/download/v3.0.3/WildFPS-3.0.3.zip)
- [Release notes](https://github.com/uncle-bone/WildFPS/releases/tag/v3.0.3)

Remove the old `WildCity`, `ForeverSmartGraphics`, `StutterAlert` and old `WildFPS` folders before you install WildFPS 3.0.3. Do not run them side by side. On first login, WildFPS copies your Forever Smart Graphics settings and your StutterAlert history once.

## Open the window

- Type `/wildfps`, `/wfps`, `/wf` or `/fsg`.
- Or click the WildFPS button on the minimap ring.
- Or click WildFPS in the AddOns list at the minimap.

The left list has **Graphics**: Overview, Profiles, Locations, Smart mode; and **Addon**: Performance, Options.

## Commands

| Command | |
|---|---|
| `/wildfps` (`/wfps`, `/wf`, `/fsg`) | open the WildFPS window |
| `/wildfps monitor` | open the Performance page |
| `/wildfps monitor on` / `off` | start or stop stutter monitoring |
| `/wildfps status` | show the current place, profile and Smart mode status |
| `/wildfps smart on` / `off` | turn Smart mode on or off |
| `/wildfps target <fps>` | set the target FPS |
| `/wildfps goal <performance\|balanced\|fidelity\|battery>` | set the Smart mode goal |
| `/wildfps findbest <fps>` | start Find my best settings |
| `/wildfps finish` / `stop` | finish or stop Find my best settings |
| `/wildfps restore` | restore your original graphics settings |
| `/wildfps whatsnew` | show what changed in this version |
| `/wildfps report` | print the graphics report |
| `/wildfps help` | list all commands |

## FPS and latency on the minimap

The minimap readout shows FPS and world latency, for example `60 fps  29 ms`. FPS and latency each have their own color: green when fine, red when not. FPS is fine at 60 or more, or at your target when your target is under 60. Latency is fine at 100 ms or less. It sits on the minimap by default. Hold the left mouse button on it and drag it where you want; the position is saved. Left-click it to open the Performance page. Turn it on or off in **Options > Show FPS on minimap**. **Reset FPS position** on the Performance page puts it back in its default spot.

Hover the readout to see the performance monitor: severity, monitoring state, Lua errors, recent hitches and top stutter sources. FPS and latency show once in the tooltip, each in green or red. There is no separate alert icon. Stutter alert pop-ups appear near the readout, or at the top centre of the screen when the readout is off.

## Performance page

The **Performance** page shows:

- Monitoring state, current FPS and latency, usual frame time, and totals since the last clear.
- Top stutter sources with hitch counts and worst frame time.
- Recent hitches, newest first.
- Lua errors and blocked actions.
- Advice based on your hitch data.
- Checkboxes for **Monitor for stutters** and **Show stutter alert pop-ups**.
- Buttons for **Copy report**, **Reset FPS position** and **Clear history**.

The minimap FPS and latency readout carries the monitor information in its hover tooltip: severity, monitoring state, Lua errors, recent hitches and top stutter sources. FPS and latency show once in that tooltip, each in green or red. Click the readout to open the Performance page. The old alert icon, StutterAlert report window, menu and minimap button are removed.

## Saved settings

WildFPS keeps everything in `WildFPSDB`: graphics settings, and `stutter` history for the performance monitor. On first login it copies settings once from `ForeverSmartGraphicsDB` and history once from `StutterAlertDB`. Old data from WildFPS 2.0.0 is ignored.

## Notes

- Automated checks: Lua 5.1 syntax check for every file, package checks in `tests/check.lua`, and a ZIP build check. See [TESTING.md](TESTING.md) for the manual in-game checklist.
- Live in-game behavior has **not** been tested yet.
- Credits: graphics code from **Forever Smart Graphics 1.1.1** by HouseLegend (MIT); stutter detection and report engine from **StutterAlert 1.2.4**; window patterns from **Forever Controller Tweaks** (MIT); all used with the authors' permission. Original WildCity content is kept in the repository history and in the local `WildCity-backup-1.2.3.zip`.
- License: MIT. See [WildFPS/LICENSE](WildFPS/LICENSE).
- Repository: https://github.com/uncle-bone/WildFPS
