// Real drag-and-drop reorder of pinned apps, driven by drag-reorder.drive.py. ISOLATED ONLY: it
// changes the favorites order. Seeds the throwaway profile with apps if it has fewer than 4.
//   .claude/scripts/oz-drive.py --extra .claude/scripts/examples/moverow-timing.py \
//       .claude/scripts/examples/drag-reorder.js -l bottomedge -f horizontal
// Add --move-to X,Y to put the menu on a given monitor first. Set OZ_ISO_CONFIG to a directory on
// the home filesystem to get realistic save costs (each move fsyncs kactivitymanagerd-statsrc).
// Healthy output: one MOVE per cell crossed, a few hundred ms apart, and the order follows the
// cursor. A run of alternating MOVEs (8->9, 9->8, ...) is the reorder feedback loop that froze
// plasmashell before commit 767da6d.
function makeSteps(t) {
    var g = globalFavoritesGrid, moves = [];
    function win(item, x, y) { var p = item.mapToItem(null, x, y); return [Math.round(p.x), Math.round(p.y)]; }
    function order() {
        var a = [];
        for (var i = 0; i < Math.min(4, g.count); i++) a.push(g.model.data(g.model.index(i, 0), Qt.DisplayRole));
        return a.join("|");
    }
    var seed = ["systemsettings.desktop", "org.kde.dolphin.desktop", "org.kde.kate.desktop", "org.kde.konsole.desktop"];
    var steps = [[0, function() {
        if (g.count < 4) seed.forEach(function(id) { rootModel.favoritesModel.addFavorite(id, -1); });
    }], [1500, function() {
        if (kicker.ozMoveLog) kicker.ozMoveLog.connect(function(from, to, t0, t1) { moves.push(from + "->" + to + " took " + (t1 - t0) + "ms"); });
        var c = [0, 1, 2, 3].map(function(i) { var p = t.cellCenter(g, i); return win(g, p.x, p.y); });
        t.log("ORDER before", order());
        t.log("READY " + JSON.stringify({ size: [root.width, root.height],
            targets: { pin0: c[0], pin1: c[1], pin2: c[2], pin3: c[3], search: win(searchField, 40, searchField.height / 2) } }));
    }]];
    var last = "";
    for (var i = 0; i < 300; i++) steps.push([200, function() {
        while (moves.length) t.log("MOVE " + moves.shift());
        var s = order() + " dragSource=" + (kicker.dragSource ? "set" : "null");
        if (s !== last) { t.log("STATE " + s); last = s; }
    }]);
    return steps;
}
