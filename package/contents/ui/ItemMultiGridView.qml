/***************************************************************************
 *   Copyright (C) 2015 by Eike Hein <hein@kde.org>                        *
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

import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

import org.kde.plasma.private.kicker as Kicker

PlasmaComponents3.ScrollView {
    id: itemMultiGrid
    anchors.fill: parent
    implicitHeight: itemColumn.implicitHeight

    signal keyNavLeft(int subGridIndex)
    signal keyNavRight(int subGridIndex)
    signal keyNavUp()
    signal keyNavDown()

    property bool grabFocus: false

    property alias model: repeater.model
    property alias count: repeater.count
    property bool isSquare: false
    property int aCellHeight
    property int aCellWidth

    readonly property Flickable flickableItem: flickable

    // Rows within this distance outside the viewport are built ahead of time for smooth scrolling.
    readonly property real windowMargin: flickable.height / 2

    PlasmaComponents3.ScrollBar.vertical.policy: PlasmaComponents3.ScrollBar.AsNeeded
    PlasmaComponents3.ScrollBar.horizontal.policy: PlasmaComponents3.ScrollBar.AlwaysOff

    onFocusChanged: {
        if (!focus) {
            for (var i = 0; i < repeater.count; i++) {
                subGridAt(i).focus = false;
            }
        }
    }

    // Scrolls the outer view by a wheel angle delta, at the same speed as Plasma's ScrollView.
    function scrollByWheel(delta) {
        var step = Application.styleHints.wheelScrollLines * 20;
        var maxY = Math.max(0, flickable.contentHeight - flickable.height);
        flickable.contentY = Math.max(0, Math.min(maxY, flickable.contentY - delta.y / 120 * step));
    }

    function subGridAt(index) {
        return repeater.itemAt(index).itemGrid;
    }

    // Plasma 6's RunnerModel lost deleteWhenEmpty, so runners without matches keep an empty
    // section. Those sections are hidden, and keyboard navigation skips them.
    function nonEmptySubGrid(from, step) {
        for (var i = from; i >= 0 && i < repeater.count; i += step) {
            var section = repeater.itemAt(i); // null while the Repeater is still creating it
            var grid = section ? section.itemGrid : null;
            if (grid && grid.count > 0) {
                return grid;
            }
        }
        return null;
    }

    function tryActivate(row, col) { // FIXME TODO: Cleanup messy algo.
        if (flickableItem.contentY > 0) {
            row = 0;
        }

        var target = null;
        var rows = 0;

        for (var i = 0; i < repeater.count; i++) {
            var grid = subGridAt(i);

            if (grid.count === 0) {
                continue;
            }

            if (rows <= row) {
                target = grid;
                rows += grid.lastRow() + 2; // Header counts as one.
            } else {
                break;
            }
        }

        if (target) {
            rows -= (target.lastRow() + 2);
            target.tryActivate(row - rows, col);
        }
    }

    Flickable {
        id: flickable

        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: itemColumn.implicitHeight

        Column {
            id: itemColumn

            width: flickable.width

            Repeater {
                id: repeater

                delegate: Item {
                    id: section

                    // The section keeps its full height so the outer view lays out and scrolls as
                    // before, but its grid only covers the rows that are inside the viewport.
                    readonly property real gridTop: gridViewLabel.height + Kirigami.Units.smallSpacing
                    readonly property int columns: Math.max(1, Math.floor(width / gridView.cellWidth))
                    readonly property real gridFullHeight: Math.ceil(gridView.count / columns) * gridView.cellHeight
                    // New sections start at y 0 until the Column places them, which would make them all
                    // look visible and build every delegate; only the first shown section really is at 0.
                    readonly property bool placed: y > 0 || itemMultiGrid.nonEmptySubGrid(0, 1) === gridView
                    readonly property real visibleTop: Math.min(gridFullHeight, Math.max(0, flickable.contentY - itemMultiGrid.windowMargin - y - gridTop))
                    readonly property real visibleBottom: section.placed
                        ? Math.min(gridFullHeight, Math.max(0, flickable.contentY + flickable.height + itemMultiGrid.windowMargin - y - gridTop))
                        : visibleTop

                    width: itemColumn.width
                    height: gridViewLabel.height + gridFullHeight + (index == repeater.count - 1 ? 0 : Kirigami.Units.smallSpacing)
                    visible: gridView.count > 0

                    property Item itemGrid: gridView

                    PlasmaExtras.Heading {
                        id: gridViewLabel
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.leftMargin: Kirigami.Units.smallSpacing
                        height: dummyHeading.height
                        wrapMode: Text.NoWrap
                        color: Kirigami.Theme.textColor
                        font.bold: true
                        font.weight: Font.DemiBold
                        level: 5
                        verticalAlignment: Qt.AlignVCenter
                        text: repeater.model.modelForRow(index) ? repeater.model.modelForRow(index).description : ""
                    }

                    Rectangle{
                        anchors.right: parent.right
                        anchors.verticalCenter: gridViewLabel.verticalCenter
                        height: 1
                        width: parent.width - gridViewLabel.implicitWidth - Kirigami.Units.largeSpacing*2
                        color: Kirigami.Theme.textColor
                        opacity: 0.15
                    }

                    MouseArea {
                        width: parent.width
                        height: parent.height
                        onClicked: root.toggle()
                    }

                    ItemGridView {
                        id: gridView

                        y: section.gridTop + section.visibleTop
                        width: parent.width
                        height: section.visibleBottom - section.visibleTop
                        viewportOffset: section.visibleTop

                        // The PC3 ScrollBar takes width from the view (PC2's overlaid it),
                        // so shrink full-width rows by the scrollbar's width.
                        cellWidth:  isSquare ? root.tileSide : aCellWidth - (itemMultiGrid.width - flickable.width)
                        cellHeight: isSquare ? root.tileSide : aCellHeight
                        iconSize: root.iconSize
                        square: isSquare
                        verticalScrollBarPolicy: PlasmaComponents3.ScrollBar.AlwaysOff
                        // Scrolling is handled by the outer view.
                        interactive: false

                        model: repeater.model.modelForRow(index)

                        onFocusChanged: {
                            if (focus) {
                                itemMultiGrid.focus = true;
                            }
                        }

                        onCountChanged: {
                            if (itemMultiGrid.grabFocus && count > 0 && itemMultiGrid.nonEmptySubGrid(0, 1) === gridView) {
                                currentIndex = 0;
                                focus = true;
                            }
                        }

                        onCurrentItemChanged: {
                            if (!currentItem) {
                                return;
                            }

                            if (index == 0 && currentRow() === 0) {
                                itemMultiGrid.flickableItem.contentY = 0;
                                return;
                            }

                            var y = currentItem.y;
                            y = contentItem.mapToItem(itemMultiGrid.flickableItem.contentItem, 0, y).y;

                            if (y < itemMultiGrid.flickableItem.contentY) {
                                itemMultiGrid.flickableItem.contentY = y;
                            } else {
                                y += isSquare ? root.tileSide : aCellHeight;
                                y -= itemMultiGrid.flickableItem.contentY;
                                y -= itemMultiGrid.flickableItem.height;

                                if (y > 0) {
                                    itemMultiGrid.flickableItem.contentY += y;
                                }
                            }
                        }

                        onKeyNavLeft: {
                            itemMultiGrid.keyNavLeft(index);
                        }

                        onKeyNavRight: {
                            itemMultiGrid.keyNavRight(index);
                        }

                        onKeyNavUp: {
                            var prevGrid = itemMultiGrid.nonEmptySubGrid(index - 1, -1);
                            if (prevGrid) {
                                prevGrid.tryActivate(prevGrid.lastRow(), currentCol());
                            } else {
                                itemMultiGrid.keyNavUp();
                            }
                        }

                        onKeyNavDown: {
                            var nextGrid = itemMultiGrid.nonEmptySubGrid(index + 1, 1);
                            if (nextGrid) {
                                nextGrid.tryActivate(0, currentCol());
                            } else {
                                itemMultiGrid.keyNavDown();
                            }
                        }
                    }

                    // Each nested grid sits in a ScrollView whose WheelHandler would swallow wheel
                    // events without scrolling anything, so catch them and scroll the outer view.
                    Kicker.WheelInterceptor {
                        anchors.fill: gridView
                        z: 1
                        onWheelMoved: delta => itemMultiGrid.scrollByWheel(delta)
                    }
                }
            }
        }
    }
}
