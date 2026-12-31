---
name: widget-testing
description: Test or reproduce bugs in the OnzeMenu widget safely — smoke-test QML changes, script clicks/keys/scrolling, measure latency, and drive real mouse input for popups and drag-and-drop in plasmoidviewer without touching the user's real favorites. Use after any QML change and whenever verifying a fix or investigating a menu bug.
---

# Testing OnzeMenu

All tooling lives in `.claude/scripts/` (see its header comments). Run from the repo root.

## Safety rules (these come from real incidents)

- **Favorites are global.** kactivitymanagerd shares the favorites list between every KDE menu on
  the machine; a widget's client id only scopes its *ordering*. Any step that adds, removes,
  reorders or launches must run in the isolated session (the default for `oz-run.sh` and
  `oz-drive.py`). `--real` is only for read-only steps: hover, typing a search, scrolling.
- **Never click a cell you haven't identified.** A "blank" pinned cell in the user's real session
  was an app, and clicking it launched it. Resolve the item under a point (`t.cellCenter`, the model's
  `count`) before clicking, even in isolation.
- Lock/Shutdown are mocked by `oz-instrument.py` and only log `OZT MOCK ...`. Don't remove that.
  Any new SessionManagement call the footer makes needs a mock there too.
  `examples/leave-button.js` tests the Leave button with logout confirmation on and off.
- Home/Settings/app launches in isolated runs still open real windows (Dolphin, System Settings,
  KCalc...). Before such a test, snapshot the window list with `oz-kwin.sh`. Afterwards, close only
  windows that weren't in the snapshot.
- `oz-drive.py` moves the user's real cursor. It refuses to press outside the test menu window.
  Keep it that way, and say so before running it.
- Stop only processes you started.

## Smoke test (after every QML change)

```bash
.claude/scripts/oz-run.sh .claude/scripts/examples/smoke.js 12 -l bottomedge -f horizontal
```
Expect `MENU visible true`, `ALLAPPS sections N entries M`, search results, `DONE`, and no
`TypeError`/`ReferenceError`. Known harmless lines:
- `trying to show an empty dialog`: the Dialog is shown before its mainItem has a size.
- The `isScreenUiReady` TypeError: plasmoidviewer noise, already filtered out.

Add `--headless` to run in an invisible KWin session of its own. Use it to run several tests at
once, each with its own `OZ_WORK` dir: visible windows take focus from each other, which closes the
menu and fails the test.

`-l`/`-f` set the location and form factor: bottomedge/topedge/leftedge/rightedge/floating, and
horizontal/vertical/planar.

## Writing steps

A steps file defines `function makeSteps(t)` returning `[[delayMs, fn], ...]`. Steps run inside
`MenuRepresentation`, so its ids work directly:
- grids: `globalFavoritesGrid`, `documentsFavoritesGrid`, `allAppsGrid`, `runnerGrid`;
- other items and models: `searchField`, `root` (the Dialog), `kicker` (the PlasmoidItem),
  `rootModel`, `runnerModel`, `dragHelper`, `contextMenu`;
- view state: `readySearch`, which switches to All apps, and `viewDocuments`, which is the
  More view.

The helper API is documented at the top of `Tester.qml`. Useful patterns:
- inner GridView of a grid: `t.find(g, x => x.hasOwnProperty("cacheBuffer") && x.hasOwnProperty("cellWidth"))`
- right-click menu: `t.actionMenuOf(grid)`, `t.menuTexts(am.menu)`, `t.menuItem(am.menu, "Remove from Favorites").action.trigger()`
- section models of All apps and search: `grid.subGridAt(i)`; `runnerModel.modelForRow(r).name/.count`
- pixel check (is something actually drawn?): `item.grabToImage(r => r.saveToFile(path))`, then
  count non-transparent pixels with Python/PIL. This is how the invisible hover highlight was proven.

For one-off timing or logging inside widget code, write an `--extra` patch file. See
`examples/moverow-timing.py`. Don't edit the real sources for instrumentation.

## Synthetic vs real input

QtTest `ev.*` events reach QML handlers but not the Wayland compositor. They're fine for clicks,
keys, wheel and hover logic. They can't open real popup windows: an ActionMenu reports
`opened=false`. They also can't start real drag-and-drop. For those, use `oz-drive.py`, which drives
a uinput virtual mouse. It needs python-evdev and membership of the `input` group:
```bash
.claude/scripts/oz-drive.py --extra .claude/scripts/examples/moverow-timing.py \
    .claude/scripts/examples/drag-reorder.js -l bottomedge -f horizontal
```
The steps file must log `READY {size, targets}`. The scenario `<steps>.drive.py` uses
`at()/move_to()/glide()/press()/release()`. `--move-to X,Y` puts the menu on a given monitor
first; get monitor geometry from `kscreen-doctor -o`.

## Translations

`oz-run.sh` never shows translations: it loads the package by path (`plasmoidviewer -a .`), and
libplasma names the translation domain after that path, not `plasma_applet_OnzeMenu`. To check
translated strings, symlink the instrumented copy into the throwaway data dir as
`plasma/plasmoids/OnzeMenu`, then run `plasmoidviewer -a OnzeMenu` from there with the same
XDG variables. Use `LANG=en_US.UTF-8 LANGUAGE=<lang>`: with only en_US generated, any other
`LANG` falls back to C, and glibc then ignores `LANGUAGE`. Plasma reads the compiled
`contents/locale/*/LC_MESSAGES/*.mo`, not the `.po` files. Rebuild them with `msgfmt` after a
translation change.

## Performance work

- `examples/search-latency.js` (can run `--real`) measures UI-thread stalls while typing.
- A 5 ms watchdog timer whose gaps exceed 40 ms is a good generic stall detector.
- The isolated profile lives in tmpfs, so Plasma's synchronous config saves cost ~0 ms there,
  against ~10-30 ms on the user's btrfs home. To reproduce disk-bound behaviour, set
  `OZ_ISO_CONFIG=$HOME/.cache/onzemenu-selftest/config` (copy the isohome config there first).
  Delete that directory afterwards.
- If a bug only shows in the real panel menus (event rates and timing differ from
  plasmoidviewer), switch to the `live-diagnose` skill.

## Comparing against the baseline

To tell a regression from existing behaviour, stash the change, rerun the same steps, then pop
the stash:
```bash
git stash -q && .claude/scripts/oz-run.sh <steps> 12 ...; git stash pop -q
```
Check `git status` afterwards.
