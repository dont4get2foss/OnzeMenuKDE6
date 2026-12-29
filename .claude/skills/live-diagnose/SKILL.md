---
name: live-diagnose
description: Diagnose OnzeMenu behaviour that only shows in the user's real Plasma panels (freezes, timing, multi-monitor positioning) by installing a logging build into their plasmashell or temporarily adding a test widget, then restoring everything. Use when plasmoidviewer tests can't reproduce a problem the user sees.
---

# Diagnosing in the real plasmashell

This changes the user's running desktop. Before anything here, get the user's explicit OK for
the specific plan: which build gets installed, how many Plasma restarts, and what they'll need
to do. Always restore afterwards.

## Instrumented build → user reproduces → read the log → restore

1. Write an `--extra` patch with `kicker.ozp(...)` calls at the points of interest, e.g. drop
   handlers, model calls with timing, `dragHelper.dragging` changes. `patch()` asserts a unique
   match, and the `ozp()` helper and watchdog are added by the build script. Use the right handler
   names: the DropArea in ItemGridView is KDE's `org.kde.draganddrop` one, whose signals are
   `dragEnter/dragMove/dragLeave/drop`, not Qt's `entered/positionChanged`.
2. Build it and smoke-load it in the viewer first. A QML error in the real panel would break the
   user's menu:
   ```bash
   W=${TMPDIR:-/tmp}/onzemenu-live
   .claude/scripts/oz-live-build.py $W --extra my-patches.py
   (cd $W && timeout 6 plasmoidviewer -a . -l bottomedge -f horizontal)
   journalctl --user --since "-1 min" -o cat _COMM=plasmoidviewer | grep -iE "error|OZP"
   ```
3. Install it and restart Plasma (that the user agreed to):
   ```bash
   kpackagetool6 -t Plasma/Applet -u $W
   setsid -f plasmashell --replace >/dev/null 2>&1
   ```
   `setsid -f` keeps plasmashell from being tied to the tool's shell.
4. Ask the user to reproduce, with concrete steps (which monitor's menu, what to drag). Wait for
   their reply.
5. Read the log, with times relative to the first line:
   ```bash
   journalctl --user --since "-15 min" -o cat _COMM=plasmashell | grep OZP \
     | awk 'NR==1{t0=$4} {$1=sprintf("%+8.3fs", ($4-t0)/1000); $4=""; print}'
   ```
   Applet ids identify the panel instances; `scrX` is that instance's screen x.
6. Restore the normal build from the current branch and restart Plasma:
   ```bash
   .claude/scripts/oz-install.sh && setsid -f plasmashell --replace >/dev/null 2>&1
   ```
   Then confirm that the new PID emits no OZP lines. Lines from the old PID can still trail in
   for a few seconds:
   ```bash
   journalctl --user --since "-1 min" -o short-precise _COMM=plasmashell | grep OZP | grep -o "plasmashell\[[0-9]*\]" | sort | uniq -c
   ```

## Live popup position checks (temporary test widget)

Plasma Dialogs without a visualParent only get their x/y honoured for authorized clients such as
plasmashell. Popup position therefore can't be verified in plasmoidviewer; it needs a real panel.
1. Install the build with `oz-install.sh`. Add a widget to a panel and give it a shortcut via
   `qdbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript '...'`, using
   `panels()`, `p.addWidget("OnzeMenu")`, `w.globalShortcut = "..."` and
   `w.currentConfigGroup = ["General"]; w.writeConfig("displayPosition", N); w.reloadConfig()`.
   Record the new widget id.
2. Toggle it with `qdbus org.kde.kglobalaccel /component/plasmashell org.kde.kglobalaccel.Component.invokeShortcut "activate widget <id>"`.
3. Read the menu window with `oz-kwin.sh`: resourceClass `org.kde.plasmashell`, frame larger
   than 300x300.
4. Clean up:
   - remove the widget (`w.remove()`);
   - check that the panel's widget count is back to what it was;
   - check that `~/.config/plasma-org.kde.plasma.desktop-appletsrc` has no leftover test
     applet;
   - check that the "activate widget <id>" shortcut is gone from kglobalaccel.

   Each instance that was ever reordered leaves a `Favorites-...instance-<id>-*` group in
   `~/.config/kactivitymanagerd-statsrc`. That's harmless, but mention it.

Don't create new panels on the user's desktop for edge tests without asking. Top, left and right
edges were never tested live for that reason.
