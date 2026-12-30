// Leave button: clicks it against the mocked SessionManagement (never the real one) and logs
// which call it made. Plasma 5 behaviour: prompt with every option, or shut down without
// asking when logout confirmation is off. Run with confirmation on (the isolated default), then
// off by pointing OZ_ISO_CONFIG at a dir whose ksmserverrc has [General] confirmLogout=false:
//   .claude/scripts/oz-run.sh .claude/scripts/examples/leave-button.js 6 -l bottomedge -f horizontal
// Expect "OZT MOCK requestLogoutPrompt called", or "requestShutdown" with confirmation off.
function makeSteps(t) {
    return [
    [0, function() {
        var footer = t.find(root.mainItem, x => x.objectName === "footerRow");
        t.log("REAL API requestLogoutPrompt", typeof footer.sessions.realApi.requestLogoutPrompt,
              "requestShutdown", typeof footer.sessions.realApi.requestShutdown);
        var leave = t.find(footer, x => x.icon && x.icon.name === "system-shutdown");
        t.log("LEAVE button", !!leave);
        leave.clicked();
    }],
    [1500, function() { t.log("WAITED"); }],   // the setting is read asynchronously
    ];
}
