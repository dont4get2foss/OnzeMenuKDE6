// Leave button: clicks it against the mocked SessionManagement (never the real one) and logs
// which call it made, first with the leaveFollowsLogoutConfirmation setting off, then on.
// Off: always "OZT MOCK requestLogoutPrompt called". On (Plasma 5 behaviour): the same, or
// "requestShutdown" when logout confirmation is off. Run with confirmation on (the isolated
// default), then off by pointing OZ_ISO_CONFIG at a dir whose ksmserverrc has
// [General] confirmLogout=false:
//   .claude/scripts/oz-run.sh .claude/scripts/examples/leave-button.js 8 -l bottomedge -f horizontal
function makeSteps(t) {
    var leave;
    return [
    [0, function() {
        var footer = t.find(root.mainItem, x => x.objectName === "footerRow");
        t.log("REAL API requestLogoutPrompt", typeof footer.sessions.realApi.requestLogoutPrompt,
              "requestShutdown", typeof footer.sessions.realApi.requestShutdown);
        leave = t.find(footer, x => x.icon && x.icon.name === "system-shutdown");
        t.log("LEAVE button", !!leave);
        kicker.configuration.leaveFollowsLogoutConfirmation = false;
        t.log("CLICK followsConfirmation=false");
        leave.clicked();
    }],
    [1500, function() {                          // the setting is read asynchronously
        kicker.configuration.leaveFollowsLogoutConfirmation = true;
        t.log("CLICK followsConfirmation=true");
        leave.clicked();
    }],
    [1500, function() { t.log("WAITED"); }],
    ];
}
