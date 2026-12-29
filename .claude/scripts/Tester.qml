import QtQuick
import QtTest
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

// Step runner injected into the menu by oz-instrument.py. The steps file is pasted at the STEPS placeholder below.
// Steps run 3 s after load (plus the first step's delay), then each after its own delay.
// Everything logs with console.warn("OZT ...") so oz-run.sh can pull it from the journal.
//
// Helpers for steps:
//   t.log(...)                 log a line prefixed "OZT"
//   t.find(item, pred)         depth-first search of the item tree; t.findAll collects all matches
//   t.actionMenuOf(grid)       the ActionMenu (right-click menu) inside a grid
//   t.menuTexts(menu)          labels of a PlasmaExtras.Menu ("--" for separators)
//   t.menuItem(menu, text)     MenuItem by label ("&" mnemonics ignored); trigger with .action.trigger()
//   t.cellCenter(grid, i)      centre of cell i in grid coordinates
//   t.gpos(item, x, y)         global position as "x,y"
//   ev                         QtTest TestEvent: ev.mouseClick(item, x, y, Qt.LeftButton, 0, -1),
//                              ev.mouseMove(...), ev.mouseWheel(...), ev.keyClick(Qt.Key_Down, 0, -1),
//                              ev.keyClickChar("a", 0, -1)
// Synthetic events reach QML handlers but not the compositor: a right-click menu opened this way
// reports opened=false on Wayland. Use oz-drive.py (real uinput input) for popups and drag-and-drop.
// Inner GridViews are found with t.find(grid, x => x.hasOwnProperty("cacheBuffer") && x.hasOwnProperty("cellWidth")).
Item {
    id: t
    visible: false
    property int stepIndex: 0
    property var steps: []

    TestEvent { id: ev }

    function log() { console.warn("OZT " + Array.prototype.slice.call(arguments).join(" ")); }
    function find(item, pred) {
        if (!item) return null;
        if (pred(item)) return item;
        var kids = item.children || [];
        for (var i = 0; i < kids.length; i++) { var r = find(kids[i], pred); if (r) return r; }
        return null;
    }
    function findAll(item, pred, acc) {
        acc = acc || [];
        if (!item) return acc;
        if (pred(item)) acc.push(item);
        var kids = item.children || [];
        for (var i = 0; i < kids.length; i++) findAll(kids[i], pred, acc);
        return acc;
    }
    function actionMenuOf(grid) { return find(grid, c => c.hasOwnProperty("actionList") && c.hasOwnProperty("opened") && c.hasOwnProperty("visualParent")); }
    function menuTexts(menu) {
        var out = [];
        if (!menu) return out;
        for (var i = 0; i < menu.content.length; i++) {
            var m = menu.content[i];
            out.push(m.separator ? "--" : (m.section ? "[" + m.text + "]" : m.text));
        }
        return out;
    }
    function menuItem(menu, text) {
        for (var i = 0; i < menu.content.length; i++) if (menu.content[i].text.replace("&", "") === text) return menu.content[i];
        return null;
    }
    function rect(r) { return r ? (r.x + "," + r.y + " " + r.width + "x" + r.height) : "null"; }
    function gpos(item, x, y) { var p = item.mapToGlobal(x || 0, y || 0); return Math.round(p.x) + "," + Math.round(p.y); }
    function cellCenter(grid, index) {
        var cols = Math.floor(grid.width / grid.cellWidth);
        return { x: (index % cols) * grid.cellWidth + grid.cellWidth / 2, y: Math.floor(index / cols) * grid.cellHeight + grid.cellHeight / 2 };
    }

//STEPS//

    Timer {
        id: runner
        repeat: false
        onTriggered: {
            var step = t.steps[t.stepIndex];
            try { step[1](); } catch (e) { t.log("EXC step", t.stepIndex, e, e.stack); }
            t.stepIndex++;
            if (t.stepIndex < t.steps.length) { interval = t.steps[t.stepIndex][0]; start(); }
            else t.log("DONE");
        }
    }
    Component.onCompleted: { steps = makeSteps(t); runner.interval = 3000 + steps[0][0]; runner.start(); }
}
