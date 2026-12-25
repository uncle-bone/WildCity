# WildFPS

> **[Download WildFPS 2.0.0 - Latest Stable](https://github.com/uncle-bone/WildFPS/releases/download/v2.0.0/WildFPS-2.0.0.zip)** ([release notes](https://github.com/uncle-bone/WildFPS/releases/tag/v2.0.0))

**Latest stable release: WildFPS 2.0.0 for World of Warcraft Forever (interface 16001, 16002).**
The package contains one install folder, `WildFPS`.

WildFPS combines two addons into one:

- **WoW Forever Adaptive Graphics 1.0.4** - situation-aware graphics profiles, Adaptive live FPS tuning, benchmark, snapshots and restore.
- **StutterAlert 1.2.4** - stutter detection, addon blame, performance report, error watch and on-screen alerts.

Both are used with the authors' permission. WildFPS replaces the old WildCity addon.

## Features

- **Situation profiles:** Open World, Major City, Dungeon / M+, Raid, PvP / Battleground and Screenshot / Max. Each profile is built from your graphics card, screen size and memory, and set as high as your hardware allows.
- **Auto-switching:** applies the profile for your zone or instance. It never changes settings during combat; a queued change waits until combat ends.
- **Adaptive mode:** fine-tunes the active profile from live FPS, one setting group at a time, never above the profile and never in combat.
- **Benchmark:** measures average FPS, 1% low and frame times, then suggests a one-step profile change.
- **Restore and snapshots:** puts back the settings captured before WildFPS changed anything.
- **Stutter detection:** records hitches, names the addon that caused them, and groups them by cause, zone, session and incident. The full report has tabs for Overview, Recent, Addons, Game, Costs, Sessions, Incidents, Errors and Share Report.
- **On-screen stutter alerts:** a tinted button near the micro menu with toasts, a live tooltip, a pull summary and a Lua error watch.
- **Movable FPS display on the minimap:** a small FPS readout attached to the minimap. Drag it anywhere to move it.

## Downloads

Install the `WildFPS` folder from the ZIP into your `Interface/AddOns` folder. Do not install the ZIP file itself.

- [WildFPS 2.0.0](https://github.com/uncle-bone/WildFPS/releases/download/v2.0.0/WildFPS-2.0.0.zip)
- [Release notes](https://github.com/uncle-bone/WildFPS/releases/tag/v2.0.0)

Remove the old `WildCity`, `WoWForeverAdaptiveGraphics` and `StutterAlert` folders before you install WildFPS. Do not run them side by side. WildFPS copies your old WildCity adaptive settings and StutterAlert history once on first login.

## Open the window

- Type `/wildfps`, `/wf`, `/wfps`, `/adaptive` or `/adgfx`.
- Or left-click the WildFPS button on the minimap.
- Or right-click the minimap button for the setup wizard.

The window has nine tabs: Overview, Profiles, Tune, Compare, Benchmark, Restore, Effective, Log and Stutter.

## Commands

| Command | |
|---|---|
| `/wildfps` (`/wf`, `/wfps`, `/adaptive`, `/adgfx`) | open the WildFPS window |
| `/wildfps wizard` | open the setup wizard |
| `/wildfps apply [world\|city\|dungeon\|raid\|pvp\|screenshot]` | apply a situation profile now |
| `/wildfps auto [on\|off]` | turn auto-switching on or off |
| `/wildfps live [on\|off\|reset]` | toggle Adaptive mode or reset its learning |
| `/wildfps notices [off\|summary\|verbose]` | chat notices level |
| `/wildfps logtab [on\|off]` | "Adaptive" chat log tab |
| `/wildfps bench [seconds]` | run the benchmark |
| `/wildfps restore` | restore your original graphics settings |
| `/wildfps minimap` | show or hide the WildFPS minimap button |
| `/wildfps fps` | show or hide the minimap FPS display |
| `/wildfps report` | open the full stutter report (same as `/sa`) |
| `/sa`, `/stutteralert` | open the full stutter report |
| `/sa on` · `/sa off` | start or stop stutter monitoring |
| `/sa reset` | reset the on-screen stutter button position |

## FPS display on the minimap

The FPS readout sits on top of the minimap by default. Hold the left mouse button on it and drag it where you want; the position is saved. Left-click it to open WildFPS. You can also hide it in **Overview** with **Show FPS display on minimap**, or with `/wildfps fps`.

The round WildFPS minimap button can also be dragged around the minimap rim.

## Stutter report

The **Stutter** tab shows monitoring state, totals, top stutter sources and recent hitches. Use **Open full stutter report** for all details, **Stutter settings (menu)** for banners, sizes, growth direction, error flash and monitoring options, and **Clear stutter history** to start fresh.

The colored button near the micro menu opens the report on left-click and the settings menu on right-click. Drag it when it is unlocked.

## Saved settings

WildFPS keeps settings in `WildFPSDB` and stutter history in `WildFPSStutterDB`. On the first login it copies settings once from `WFAdaptiveGraphicsDB` and history once from `StutterAlertDB`.

## Notes

- Automated checks: Lua 5.1 syntax check for every file, package checks in `tests/check.lua`, and a ZIP build check. See [TESTING.md](TESTING.md) for the manual in-game checklist.
- Live in-game behavior has **not** been tested yet.
- Credits: adaptive graphics code from **WoW Forever Adaptive Graphics 1.0.4**; stutter detection and reporting code from **StutterAlert 1.2.4**; both used with the authors' permission. Original WildCity content is kept in the repository history and in the local `WildCity-backup-1.2.3.zip`.
- License: MIT. See [WildFPS/LICENSE](WildFPS/LICENSE).
- Repository: https://github.com/uncle-bone/WildFPS
