# WildFPS manual test checklist

Automated checks run with Lua 5.1:

```
find WildFPS -name '*.lua' -print0 | xargs -0 luac5.1 -p
lua5.1 tests/check.lua
```

Live behavior has not been tested yet. Use this list in the game after installing the `WildFPS` folder and restarting the client.

## Install and first login

- [ ] Remove `WildCity`, `WoWForeverAdaptiveGraphics` and `StutterAlert` folders first.
- [ ] WildFPS appears in the AddOns list with version 2.0.0.
- [ ] No Lua errors on login or `/reload`.
- [ ] `/wildfps` opens the window; all nine tabs open and show data.
- [ ] Old adaptive settings and old StutterAlert history are present on first login.

## Adaptive graphics

- [ ] Overview shows the graphics card, resolution, refresh rate, frame cap and base level.
- [ ] Profiles tab lists six situations with levels and targets.
- [ ] Auto-switch changes the profile on a zone change, but not in combat.
- [ ] Apply, Compare and Effective values agree with the live CVars.
- [ ] Benchmark runs for 30 seconds and reports average FPS and 1% low.
- [ ] Restore originals puts the original settings back.

## Minimap

- [ ] The WildFPS round minimap button shows at the minimap rim; drag moves it.
- [ ] Left-click opens the window; right-click opens the setup wizard.
- [ ] The FPS readout shows on top of the minimap and updates about twice a second.
- [ ] Drag the FPS readout to a new place; it stays there after `/reload` and after a new login.
- [ ] Left-click the FPS readout opens the window.
- [ ] **Overview > Show FPS display on minimap** and `/wildfps fps` hide and show the readout.

## Stutter detection

- [ ] The colored button near the micro menu is visible.
- [ ] The **Stutter** tab shows monitoring state, totals, top sources and recent hitches.
- [ ] **Open full stutter report** opens the report window with all tabs.
- [ ] **Stutter settings (menu)** opens the right-click menu.
- [ ] **Clear stutter history** resets totals after a confirmation from the report.
- [ ] Left-click the colored button opens the report; right-click opens the menu.
- [ ] Stutter toasts appear when a hitch happens; pull summary appears after combat.
- [ ] `/sa`, `/sa on`, `/sa off` and `/sa reset` work.
- [ ] No Lua errors from the profiler, errors watch or report on this client.
