# OnzeMenu 11 (Plasma 6)

A Windows-11-style application launcher plasmoid, forked from KDE's Kicker/Dashboard. It is
pure QML/JS with no build step: the plasmoid package is `package/`, and its plugin id is
`OnzeMenu`. It was ported from Plasma 5 to Plasma 6 / Qt 6 in December 2026.

## Layout

- `package/metadata.json`: plugin metadata (KPackageStructure, X-Plasma-API-Minimum-Version 6.0).
- `package/contents/config/main.xml`: settings schema. `displayPosition`: 0 Default (next to the
  panel button), 1 Center, 2 Center bottom (the default value).
- `package/contents/ui/`
  - `main.qml`: the `PlasmoidItem` (id `kicker`). It owns the Kicker models: `rootModel`
    (apps, plus the favorites model `rootModel.favoritesModel` initialised per instance), and
    `runnerModel` (search). It also holds `dragHelper` and `processRunner`.
  - `CompactRepresentation.qml`: the panel button. It creates the menu dialog, passing
    `appletItem` (the button).
  - `MenuRepresentation.qml`: the popup, a `PlasmaCore.Dialog`. It holds `popupPosition()`, the
    search field, and four grids:
    - pinned apps: `globalFavoritesGrid`, an ItemGridView;
    - recent files: `documentsFavoritesGrid`, an ItemGridView3;
    - All apps and search results: `allAppsGrid` and `runnerGrid`, ItemMultiGridViews.

    It also contains the Footer.
  - `ItemGridView.qml` / `ItemGridView3.qml`: grid views with hover, keyboard navigation,
    right-click menus and drag-to-reorder. The two are near-duplicates, so fix bugs in both.
  - `ItemMultiGridView.qml`: the sectioned list (one inner ItemGridView per section) used by
    All apps and search. On `enhancements`, inner grids are windowed to the viewport; see the
    Plasma 6 notes below.
  - Delegates: `ItemGridDelegate*.qml`. Right-click menus: `ActionMenu.qml`, with actions built in
    `code/tools.js`. Footer: `Footer.qml` (user, lock and shutdown via `SessionManagement`).
    Also `Clock.qml`, `AToolButton.qml`, and the settings page `ConfigGeneral.qml`.
- `package/translate/`: `.po` files. `merge.sh` regenerates the template and reads its metadata
  from `metadata.json`.

## Branches and workflow

- `plasma6-port` holds the port plus fixes for Plasma-6-only regressions. `enhancements` is built
  on top of it with new improvements. `main` is the release branch: `plasma6-port` is merged
  (fast-forward) into it and releases are tagged (`v1.00` and up, with a matching `-enhanced` tag
  on `enhancements`). Use the `release` skill to make one. The Plasma 5 upstream is `acd2821`.
- Fix regressions on `plasma6-port`, then cherry-pick them into `enhancements`. The user's
  installed copy is built from `enhancements`.
- Install or update with `.claude/scripts/oz-install.sh`. It checks that the installed copy
  matches `package/`. Running panels only pick up changes after a Plasma restart
  (`plasmashell --replace &`). Leave the restart to the user unless they ask for it.
- GPL-2 §2a: every upstream file changed in `package/` carries a "Modified by dont4get2foss …" comment
  under its copyright header, and `package/MODIFICATIONS` lists the changes. When you change an
  upstream file for the first time, add the comment and a line to `MODIFICATIONS`.
- Commits: one logical change each. Use a short imperative subject, and a body that explains the
  cause, not just the change.
- `.gitignore` ignores `build*`, `test*` and `check*` **at any depth**, so new files with those
  name prefixes are silently never committed.

## Testing

Use the `widget-testing` skill. `.claude/scripts/oz-run.sh` runs an instrumented copy in plasmoidviewer
inside a private D-Bus session with throwaway XDG dirs. Smoke-test every QML change:
```bash
.claude/scripts/oz-run.sh .claude/scripts/examples/smoke.js 12 -l bottomedge -f horizontal
```
Hard rules:
- **Favorites are shared by every KDE menu on the machine** via kactivitymanagerd. Anything that
  adds, removes, reorders or launches runs isolated, never against the real session.
- Never click an item you haven't identified.
- Lock and shutdown stay mocked.
- Real mouse input (`oz-drive.py`) moves the user's actual cursor.

When plasmoidviewer can't reproduce something the user sees in their panels, use the
`live-diagnose` skill. It needs the user's consent, and you restore the normal build afterwards.

Upstream sources are worth reading when behaviour is unclear. The Kicker **C++ plugin** lives in
plasma-workspace `applets/kicker/` (not plasma-desktop); Kicker's QML lives in plasma-desktop
`applets/kicker/`; the KRunner models live in frameworks/krunner. Clone with `--depth 1`
(`--branch Plasma/5.27` for the Plasma 5 versions). Raw invent.kde.org URLs for these paths 404.

## Plasma 6 / Qt 6 notes (each one cost a bug)

- A `PlasmaCore.Dialog` is a window, so it has no `parent` item. Code that positions the popup
  uses the `appletItem` passed in from CompactRepresentation.
- `PlasmoidItem.availableScreenRect` is screen-relative and `screenGeometry` is absolute. Every
  branch of `popupPosition()` must add the screen offset (the left-edge branch once didn't).
- `PlasmaExtras.Highlight` only draws its hover frame when it *is* the view's highlight. Nested
  inside a wrapper Item it falls back to the transparent "normal" frame, so set `hovered: true`.
  Plasma 5's PC2 Highlight forced it on.
- The PC3 `ScrollView` adds a `Kirigami.WheelHandler` that swallows wheel events in nested views.
  ItemMultiGridView puts a `Kicker.WheelInterceptor` over each inner grid and scrolls the outer
  Flickable itself.
- `RunnerModel` with an empty `runners` list returns nothing (Plasma 5 used every enabled runner),
  so `main.qml` lists every standard runner; RunnerModel drops ones the user disabled or that
  aren't installed. Ids: `ls /usr/lib/qt6/plugins/kf6/krunner/` and `X-KDE-PluginInfo-Name` in
  `/usr/share/krunner/dbusplugins/*.desktop`.
- `RunnerModel` also lost `deleteWhenEmpty`: runners without matches keep an empty section.
  ItemMultiGridView hides those, and its key navigation skips them (`nonEmptySubGrid()`).
- Kicker's C++ reads `hiddenApplications` via `appletInterface.configuration`. A PlasmoidItem has
  no such property, so `main.qml` declares `configuration: Plasmoid.configuration` on it; without
  it "Hide Application" vanishes and hidden apps reappear.
- Kicker's activities consumer lost `runningActivities`. `tools.js` falls back to `activities`.
- Qt 6 no longer injects signal parameters; declare them (`onFooChanged: value => { ... }`).
- Launching an item closes the menu, which can null `pressedItem` mid-handler. Read what you
  need before calling `trigger()`.
- Search result models re-sort as results arrive (`layoutChanged`), and a view then rebuilds all
  its delegates. With every row built up front, typing a search stalls the UI for hundreds of ms.
  On `enhancements` (commit 24a2bc5), the nested grids in ItemMultiGridView aren't given their
  full height: each is sized to its visible part (`viewportOffset`, `cacheBuffer: 0`), so only
  on-screen rows exist. Keep it that way.
- Drag-to-reorder: `favoritesModel.moveRow()` saves the order to disk synchronously (about 20 ms),
  and delegates only move on the next frame. Call `gridView.forceLayout()` right after `moveRow`.
  Otherwise fast Wayland drag events hit-test stale positions and bounce the item back and forth,
  which froze plasmashell for seconds.
- The PC3 `ScrollBar` takes width away from its view (PC2's drew over the content). Anything sized
  from the ScrollView's width must subtract the scrollbar, or full-width rows are clipped and
  `floor(width / cellWidth)` becomes 0 columns, which breaks keyboard navigation.
- The DropArea in the grids is `org.kde.draganddrop`'s (`dragEnter/dragMove/dragLeave/drop`);
  drags start through `Kicker.DragHelper`, and `kicker.dragSource` tracks the item being dragged.
- `PlasmaExtras.Menu`'s `status` values are Opening=0, Open=1, Closing=2, Closed=3. Its items are
  in `content`, and each MenuItem has an `action`.
- `QML MenuRepresentation: trying to show an empty dialog` is logged on every open: the Dialog is
  shown before its mainItem gets a size. It's harmless and not yet fixed.

## Known open issues

- With the menu on the desktop rather than a panel, the fallback position in `popupPosition()`
  ignores the screen offset on non-primary screens.
- Top, left and right panel edges have never been checked in a live Plasma session.
