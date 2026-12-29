/***************************************************************************
 *   Copyright (C) 2013-2014 by Eike Hein <hein@kde.org>                   *
 *                                                                         *
 *   This program is free software; you can redistribute it and/or modify  *
 *   it under the terms of the GNU General Public License as published by  *
 *   the Free Software Foundation; either version 2 of the License, or     *
 *   (at your option) any later version.                                   *
 *                                                                         *
 *   This program is distributed in the hope that it will be useful,       *
 *   but WITHOUT ANY WARRANTY; without even the implied warranty of        *
 *   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the         *
 *   GNU General Public License for more details.                          *
 *                                                                         *
 *   You should have received a copy of the GNU General Public License     *
 *   along with this program; if not, write to the                         *
 *   Free Software Foundation, Inc.,                                       *
 *   51 Franklin Street, Fifth Floor, Boston, MA  02110-1301  USA .        *
 ***************************************************************************/
// Modified by dont4get2foss in December 2026: ported to Plasma 6 / Qt 6, with fixes.
// See package/MODIFICATIONS and the git history for details.

import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami

import "code/tools.js" as Tools

Item {
    id: root

    readonly property bool inPanel: (Plasmoid.location === PlasmaCore.Types.TopEdge
        || Plasmoid.location === PlasmaCore.Types.RightEdge
        || Plasmoid.location === PlasmaCore.Types.BottomEdge
        || Plasmoid.location === PlasmaCore.Types.LeftEdge)
    readonly property bool vertical: (Plasmoid.formFactor === PlasmaCore.Types.Vertical)
    readonly property bool useCustomButtonImage: (Plasmoid.configuration.useCustomButtonImage
        && Plasmoid.configuration.customButtonImage.toString().length !== 0)
    property QtObject dashWindow: null

    Plasmoid.status: dashWindow && dashWindow.visible ? PlasmaCore.Types.RequiresAttentionStatus : PlasmaCore.Types.PassiveStatus

    readonly property bool shouldHaveIcon: vertical || Plasmoid.icon !== ""
    readonly property bool shouldHaveLabel: !vertical && Plasmoid.configuration.menuLabel !== ""

    readonly property var sizing: {
        const displayedIcon = buttonIcon.valid ? buttonIcon : buttonIconFallback;

        let impWidth = 0;
        if (shouldHaveIcon) {
            impWidth += displayedIcon.width;
        }
        if (shouldHaveLabel) {
            impWidth += labelTextField.contentWidth + labelTextField.Layout.leftMargin + labelTextField.Layout.rightMargin;
        }
        const impHeight = Math.max(Kirigami.Units.iconSizes.sizeForLabels, displayedIcon.height);

        // at least square, but can be wider/taller
        if (root.inPanel) {
            if (root.vertical) {
                return {
                    minimumWidth: -1,
                    maximumWidth: -1,
                    minimumHeight: -1,
                    maximumHeight: impHeight,
                };
            } else { // horizontal
                return {
                    minimumWidth: impWidth,
                    maximumWidth: impWidth,
                    minimumHeight: -1,
                    maximumHeight: -1,
                };
            }
        } else {
            return {
                minimumWidth: impWidth,
                maximumWidth: -1,
                minimumHeight: Kirigami.Units.iconSizes.small,
                maximumHeight: -1,
            };
        }
    }

    implicitWidth: Kirigami.Units.iconSizes.medium
    implicitHeight: Kirigami.Units.iconSizes.medium

    Layout.minimumWidth: sizing.minimumWidth
    Layout.maximumWidth: sizing.maximumWidth
    Layout.minimumHeight: sizing.minimumHeight
    Layout.maximumHeight: sizing.maximumHeight

    RowLayout {
        id: iconLabelRow
        anchors.fill: parent
        spacing: 0

        Kirigami.Icon {
            id: buttonIcon

            Layout.fillWidth: root.vertical
            Layout.fillHeight: !root.vertical
            Layout.preferredWidth: root.vertical ? -1 : height / (implicitHeight / implicitWidth)
            Layout.preferredHeight: !root.vertical ? -1 : width * (implicitHeight / implicitWidth)
            Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
            source: root.useCustomButtonImage ? Plasmoid.configuration.customButtonImage : Plasmoid.configuration.icon
            active: mouseArea.containsMouse
            // A custom icon could also be rectangular. However, if a square, custom, icon is given, assume it
            // to be an icon and round it to the nearest icon size again to avoid scaling artefacts.
            roundToIconSize: implicitHeight === implicitWidth
            visible: valid
        }

        Kirigami.Icon {
            id: buttonIconFallback
            // fallback is assumed to be square
            Layout.fillWidth: root.vertical
            Layout.fillHeight: !root.vertical
            Layout.preferredWidth: root.vertical ? -1 : height
            Layout.preferredHeight: !root.vertical ? -1 : width
            Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter

            source: buttonIcon.valid ? null : Tools.defaultIconName
            active: mouseArea.containsMouse
            visible: !buttonIcon.valid && Plasmoid.icon !== ""
        }

        PC3.Label {
            id: labelTextField

            Layout.fillHeight: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing

            text: Plasmoid.configuration.menuLabel
            horizontalAlignment: Text.AlignLeft
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.NoWrap
            font.pixelSize: Plasmoid.configuration.textLabelFontsize
            minimumPointSize: Kirigami.Theme.smallFont.pointSize
            visible: root.shouldHaveLabel
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        onClicked: dashWindow.toggle()
    }

    Component {
        id: menuComponent
        MenuRepresentation {}
    }

    Connections {
        target: Plasmoid
        function onActivated() {
            if (root.dashWindow) {
                root.dashWindow.toggle();
            }
        }
    }

    Component.onCompleted: {
        dashWindow = menuComponent.createObject(root, { appletItem: root });
    }
}
