// Modified by dont4get2foss in December 2026: ported to Plasma 6 / Qt 6, with fixes.
// See package/MODIFICATIONS and the git history for details.

import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

Rectangle{

    id:item

    implicitHeight: Math.floor( Kirigami.Units.gridUnit * 1.8)
    width: Math.floor(lb.implicitWidth + Kirigami.Units.smallSpacing * 5 + icon.width)


    border.width: 1
    border.color: mouseItem.containsMouse ? Kirigami.Theme.highlightColor  : colorWithAlpha(Kirigami.Theme.textColor,0.2)
    radius: 2
    color: Kirigami.Theme.backgroundColor
    smooth: Plasmoid.configuration.iconSmooth


    property alias text: lb.text
    property bool flat: false
    property alias iconName: icon.source
    property bool mirror: false

    signal clicked

    RowLayout{
        id: row
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.smallSpacing * 2
        anchors.rightMargin: Kirigami.Units.smallSpacing * 2
        spacing: Kirigami.Units.smallSpacing
        LayoutMirroring.enabled: mirror

        PlasmaComponents3.Label {
            id: lb
            color: Kirigami.Theme.textColor
        }
        Kirigami.Icon {
            id: icon
            implicitHeight: Kirigami.Units.gridUnit
            implicitWidth: implicitHeight
            smooth: Plasmoid.configuration.iconSmooth
        }
    }

    MouseArea {
        id: mouseItem
        hoverEnabled: true
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: item.clicked()
    }

}
