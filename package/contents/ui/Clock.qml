/*
 *   Copyright 2016 David Edmundson <davidedmundson@kde.org>
 *
 *   This program is free software; you can redistribute it and/or modify
 *   it under the terms of the GNU Library General Public License as
 *   published by the Free Software Foundation; either version 2 or
 *   (at your option) any later version.
 *
 *   This program is distributed in the hope that it will be useful,
 *   but WITHOUT ANY WARRANTY; without even the implied warranty of
 *   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *   GNU General Public License for more details
 *
 *   You should have received a copy of the GNU Library General Public
 *   License along with this program; if not, write to the
 *   Free Software Foundation, Inc.,
 *   51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
 */
// Modified by dont4get2foss in December 2026: ported to Plasma 6 / Qt 6, with fixes.
// See package/MODIFICATIONS and the git history for details.

import QtQuick
import QtQuick.Layouts

import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: clock

    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    property date currentDateTime: new Date()

    Layout.fillWidth: true

    Item {
        Layout.fillHeight: true
    }
    PlasmaComponents3.Label {
        text: Qt.formatTime(clock.currentDateTime)
        color: Kirigami.Theme.textColor
        style: clock.softwareRendering ? Text.Outline : Text.Normal
        styleColor: clock.softwareRendering ? Kirigami.Theme.backgroundColor : "transparent" //no outline, doesn't matter
        font.pointSize: 24
        Layout.alignment: Qt.AlignHCenter
    }
    PlasmaComponents3.Label {
        text: clock.currentDateTime.toLocaleDateString(Qt.locale(), Locale.LongFormat)
        color: Kirigami.Theme.textColor
        style: clock.softwareRendering ? Text.Outline : Text.Normal
        styleColor: clock.softwareRendering ? Kirigami.Theme.backgroundColor : "transparent" //no outline, doesn't matter
        font.pointSize: 11
        Layout.alignment: Qt.AlignHCenter
    }
    Item {
        Layout.fillHeight: true
    }
    Timer {
        // Only tick while the clock is actually shown.
        running: clock.visible
        repeat: true
        triggeredOnStart: true
        interval: 1000
        onTriggered: clock.currentDateTime = new Date()
    }
}
