// Modified by dont4get2foss in December 2026: ported to Plasma 6 / Qt 6, with fixes.
// See package/MODIFICATIONS and the git history for details.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtCore
import Qt5Compat.GraphicalEffects

import org.kde.plasma.plasmoid
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.sessions as Sessions
import org.kde.coreaddons as KCoreAddons // kuser
import org.kde.kirigami as Kirigami



RowLayout {

    spacing: Kirigami.Units.largeSpacing

    KCoreAddons.KUser { id: kuser }

    Sessions.SessionManagement { id: sessionManagement }

    // Runs a shell command without keeping a reference to it.
    P5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: sourceName => disconnectSource(sourceName)

        function exec(cmd) {
            connectSource(cmd);
        }
    }

    // Leave: always prompt with every option (sleep, restart, shut down, log out). With the
    // leaveFollowsLogoutConfirmation setting, behave like Plasma 5 instead: prompt, or
    // shut down straight away if the user turned logout confirmation off. Plasma 6's
    // requestShutdown() prompts with Shut Down only, so read the setting SessionManagement uses
    // and choose the call here. If it can't be read, prompt.
    P5Support.DataSource {
        id: leaveAction
        engine: "executable"
        connectedSources: []
        readonly property string readConfirmLogout:
            "kreadconfig6 --file ksmserverrc --group General --key confirmLogout --default true"
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            if (String(data["stdout"]).trim() === "false")
                sessionManagement.requestShutdown(); // obeys the setting: no prompt
            else
                sessionManagement.requestLogoutPrompt();
        }

        function trigger() {
            connectSource(readConfirmLogout);
        }
    }

    Kirigami.Icon {
        id: iconUser
        source: kuser.faceIconUrl.toString() || "user-identity"
        Layout.preferredHeight: parent.height * 0.9
        Layout.preferredWidth: Layout.preferredHeight
        Layout.alignment: Qt.AlignVCenter

        // Crop the avatar to fit in a circle, like the lock and login screens
        // but don't on software rendering where this won't render
        layer.enabled: iconUser.GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: OpacityMask {
            // this Rectangle is a circle due to radius size
            maskSource: Rectangle {
                width: iconUser.width
                height: iconUser.height
                radius: height / 2
                visible: false
            }
        }
    }

    PlasmaExtras.Heading {
        wrapMode: Text.NoWrap
        color: Kirigami.Theme.textColor
        level: 3
        font.bold: true
        text: kuser.fullName
    }

    Item {
        Layout.fillWidth: true
    }

    PlasmaComponents3.ToolButton {
        icon.name: "user-home"
        onClicked: Qt.openUrlExternally(StandardPaths.writableLocation(StandardPaths.HomeLocation))
        ToolTip.delay: 1000
        ToolTip.timeout: 1000
        ToolTip.visible: hovered
        ToolTip.text: i18n("User Home")
    }

    PlasmaComponents3.ToolButton {
        icon.name: "configure"
        onClicked: executable.exec("systemsettings")
        ToolTip.delay: 1000
        ToolTip.timeout: 1000
        ToolTip.visible: hovered
        ToolTip.text: i18n("System Preferences")
    }

    PlasmaComponents3.ToolButton {
        icon.name: "system-lock-screen"
        onClicked: sessionManagement.lock()
        ToolTip.delay: 1000
        ToolTip.timeout: 1000
        ToolTip.visible: hovered
        ToolTip.text: i18n("Lock Screen")
        visible: sessionManagement.canLock
    }

    PlasmaComponents3.ToolButton {
        icon.name: "system-shutdown"
        onClicked: {
            if (Plasmoid.configuration.leaveFollowsLogoutConfirmation)
                leaveAction.trigger();
            else
                sessionManagement.requestLogoutPrompt();
        }
        ToolTip.delay: 1000
        ToolTip.timeout: 1000
        ToolTip.visible: hovered
        ToolTip.text: i18n("Leave ...")
    }
}
