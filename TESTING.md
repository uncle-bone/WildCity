# WildFPS manual test checklist

Automated checks run with Lua 5.1:

```
find WildFPS -name '*.lua' -print0 | xargs -0 luac5.1 -p
lua5.1 tests/check.lua
```

Live behavior has not been tested yet. Use this list in the game after installing the `WildFPS` folder and restarting the client.

## Install and first login

- [ ] Remove the `WildCity`, `ForeverSmartGraphics`, `StutterAlert` and old `WildFPS` folders first.
- [ ] WildFPS 3.0.3 appears in the AddOns list and in the minimap AddOns list.
- [ ] No Lua errors appear on login or `/reload`.
- [ ] Your old Forever Smart Graphics profiles, locations, Smart settings and target FPS are still there.
- [ ] Your old StutterAlert history is copied into the performance monitor.

## Location fix

- [ ] Go to Stormwind City (or another capital). The status strip shows **City**, not Open world.
- [ ] The Locations page marks **City** as "you are here".
- [ ] The tooltip on the minimap FPS readout shows Stormwind City · City.
- [ ] Enter an inn in a small town: it stays Open world unless its zone is a capital.
- [ ] Enter a dungeon or raid: the place type changes as before.

## Window

- [ ] `/wildfps`, `/wfps`, `/wf`, `/fsg`, the minimap button and the AddOns list open the same window.
- [ ] The left list shows Graphics (Overview, Profiles, Locations, Smart mode) and Addon (Performance, Options).
- [ ] **Performance** is above **Options** in the Addon group.
- [ ] Profile switching, Smart mode and Find my best settings still work as before.

## FPS and latency readout

- [ ] Options > **Show FPS on minimap** turns the readout on.
- [ ] The readout shows FPS and world latency in ms (for example `60 fps  29 ms`), and updates every half second.
- [ ] Its FPS and latency each have their own color: green when fine, red when not. FPS is fine at 60 or more (or at your target under 60). Latency is fine at 100 ms or less.
- [ ] Hold left-click and drag it to a new place. Release. The new place is kept after `/reload`.
- [ ] Left-click the readout without dragging. The Performance page opens.
- [ ] Hover the readout: the tooltip shows the place, profile, FPS and latency (each in green or red, and each only once), Smart status, monitor severity, recent hitches, top stutter sources and last changes.

## Performance monitor

- [ ] There is no separate alert icon on screen.
- [ ] Hover the minimap readout: the tooltip shows monitor state (severity), recent hitches and top sources.
- [ ] Performance > **Show stutter alert pop-ups** controls the alert notices.
- [ ] Performance > **Monitor for stutters** turns stutter recording on and off.
- [ ] Cause a hitch or wait for one: a short alert appears near the minimap readout (or at the top centre of the screen when the readout is off), and the Performance page lists it under Recent hitches.
- [ ] Top stutter sources lists addons after addon hitches.
- [ ] Lua errors and blocked actions appear when one happens, and in the readout tooltip.
- [ ] Advice shows text after enough hitch data exists.
- [ ] **Copy report** opens the report text; Ctrl+C copies it and Esc closes it.
- [ ] **Clear history** asks first, then clears the hitch list, errors, sessions and advice.
- [ ] **Reset FPS position** puts the minimap readout back in its default place.
- [ ] `/wildfps monitor` opens the Performance page.
- [ ] `/wildfps monitor off` and `/wildfps monitor on` stop and start monitoring.

## One addon check

- [ ] StutterAlert is not installed or loaded. WildFPS still records stutters and shows alerts.
- [ ] There is no second stutter window, right-click menu or separate minimap button.
- [ ] Only `WildFPSDB` is written as the new saved table; old `ForeverSmartGraphicsDB` and `StutterAlertDB` are only read for the first copy.
