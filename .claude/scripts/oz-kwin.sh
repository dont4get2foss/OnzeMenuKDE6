#!/bin/bash
# Run a one-shot KWin script and print what it logs with out(...).
#
# usage: oz-kwin.sh '<js body>'
#   oz-kwin.sh 'out(workspace.cursorPos.x + " " + workspace.cursorPos.y);'
#   oz-kwin.sh 'workspace.windowList().forEach(function(w){ var g = w.frameGeometry;
#       out(w.resourceClass + " " + g.x + "," + g.y + " " + g.width + "x" + g.height); });'
#
# KWin 6 notes: windows are workspace.windowList(); geometry is w.frameGeometry (includes
# decorations); w.internalId is a QUuid (compare with .toString()). Plasma Dialogs (the menu
# popup) are dock-type windows with resourceClass "org.kde.plasmashell" (or "plasmoidviewer").
# Moving a window: w.frameGeometry = {x:.., y:.., width: g.width, height: g.height}.
# Read-only queries are harmless; never close or move windows the user owns.
set -u
f=$(mktemp --suffix=.js)
name=ozkwq$RANDOM
cat > "$f" <<JS
(function(){ function out(s){ console.info("OZKWQ $name " + s); }
$1
})();
JS
since=$(date '+%Y-%m-%d %H:%M:%S')
id=$(qdbus org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript "$f" "$name")
qdbus org.kde.KWin "/Scripting/Script$id" org.kde.kwin.Script.run >/dev/null 2>&1 \
    || qdbus org.kde.KWin /Scripting org.kde.kwin.Scripting.start >/dev/null
sleep 0.4
qdbus org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript "$name" >/dev/null
journalctl --user --since "$since" --no-pager -o cat | grep "OZKWQ $name" | sed "s/^.*OZKWQ $name //"
rm -f "$f"
