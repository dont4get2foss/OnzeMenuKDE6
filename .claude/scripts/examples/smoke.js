// Smoke test: the menu opens and its main parts are alive. Safe in isolation; also read-only, so
// it may run with --real. Expect no TypeError/ReferenceError lines in the output.
//   .claude/scripts/oz-run.sh .claude/scripts/examples/smoke.js 12 -l bottomedge -f horizontal
function makeSteps(t) {
    return [
    [0, function() {
        t.log("MENU visible", root.visible, "size", root.width + "x" + root.height,
              "pinned", globalFavoritesGrid.count, "recent", documentsFavoritesGrid.count);
        t.log("FOOTER", !!t.find(root.mainItem, x => x.objectName === "footerRow"));
        readySearch = true;                       // the "All apps" view
    }],
    [800, function() {
        var entries = 0;
        for (var i = 0; i < allAppsGrid.count; i++) entries += allAppsGrid.subGridAt(i).count;
        t.log("ALLAPPS sections", allAppsGrid.count, "entries", entries);
        readySearch = false;
        searchField.text = "settings";            // runs the search runners
    }],
    [1500, function() {
        var rows = [];
        for (var r = 0; r < runnerModel.count; r++) rows.push(runnerModel.modelForRow(r).name + ":" + runnerModel.modelForRow(r).count);
        t.log("SEARCH runners", JSON.stringify(runnerModel.runners), "results", JSON.stringify(rows));
        searchField.text = "";
    }],
    ];
}
