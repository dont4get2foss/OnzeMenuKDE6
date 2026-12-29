// Typing latency: types a word at a steady 120 ms per key and reports how long the UI thread was
// blocked (gaps > 40 ms in a 5 ms timer). Blocked time is what makes typed letters show up in bursts.
// Read-only, so it can run with --real to see the user's real search results:
//   .claude/scripts/oz-run.sh --real .claude/scripts/examples/search-latency.js 13 -l bottomedge -f horizontal
// Reference (2026-12-28, "firefox"): ~640-900 ms blocked before the windowed-list change, ~120-180 ms after.
function makeSteps(t) {
    var word = "firefox", i = 0, t0 = 0, lastTick = 0, keyTimes = [], stalls = [];
    var wd = Qt.createQmlObject('import QtQuick; Timer { interval: 5; repeat: true }', t);
    wd.triggered.connect(function() {
        var now = Date.now();
        if (lastTick && now - lastTick > 40) stalls.push([lastTick - t0, now - lastTick]);
        lastTick = now;
    });
    var typer = Qt.createQmlObject('import QtQuick; Timer { interval: 120; repeat: true }', t);
    typer.triggered.connect(function() {
        if (i >= word.length) { typer.stop(); return; }
        keyTimes.push(Date.now() - t0);
        ev.keyClickChar(word[i++], 0, -1);
    });
    return [
    [0, function() { searchField.forceActiveFocus(); t0 = Date.now(); lastTick = 0; wd.start(); typer.start(); }],
    [4000, function() {
        wd.stop();
        var total = 0, max = 0;
        stalls.forEach(function(s) { total += s[1]; max = Math.max(max, s[1]); });
        t.log("KEYS sent at ms", JSON.stringify(keyTimes));
        t.log("STALLS >40ms [startMs, durationMs]", JSON.stringify(stalls));
        t.log("TOTAL blocked ms", total, "max", max, "sections", runnerModel.count);
        searchField.text = "";
    }],
    ];
}
