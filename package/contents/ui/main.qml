/***************************************************************************
 *   Copyright (C) 2014-2015 by Eike Hein <hein@kde.org>                   *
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
import org.kde.plasma.components as PlasmaComponents3
import org.kde.ksvg as KSvg

import org.kde.plasma.private.kicker as Kicker

PlasmoidItem {
    id: kicker

    // Kicker's C++ reads and writes the hiddenApplications setting through the "configuration"
    // property of its appletInterface (this item). Plasma 5's plasmoid object had one; a Plasma 6
    // PlasmoidItem doesn't, which silently disabled "Hide Application" and hiding itself.
    readonly property QtObject configuration: Plasmoid.configuration

    anchors.fill: parent

    signal reset

    preferredRepresentation: fullRepresentation
    compactRepresentation: null
    fullRepresentation: compactRepresentationComponent

    // The menu is a separate window, so activation must not toggle the (inline) full representation.
    activationTogglesExpanded: false
    hideOnWindowDeactivate: true

    property Item dragSource: null

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Edit Applications…")
            icon.name: "kmenuedit"
            visible: Plasmoid.immutability !== PlasmaCore.Types.SystemImmutable
            onTriggered: processRunner.runMenuEditor()
        }
    ]

    Component {
        id: compactRepresentationComponent
        CompactRepresentation {}
    }

    readonly property Kicker.RootModel rootModel: Kicker.RootModel {
        id: rootModel
        autoPopulate: false

        appletInterface: kicker

        flat: true // have categories, but no subcategories
        showSeparators: false
        showTopLevelItems: false

        showAllApps: true
        showAllAppsCategorized: true
        showRecentApps: true
        showRecentDocs: true
        showRecentFolders: false
        showPowerSession: false

        Component.onCompleted: {
            favoritesModel.initForClient("org.kde.plasma.kickoff.favorites.instance-" + Plasmoid.id)

            if (!Plasmoid.configuration.favoritesPortedToKAstats) {
                if (favoritesModel.count < 1) {
                    favoritesModel.portOldFavorites(Plasmoid.configuration.favoriteApps);
                }
                Plasmoid.configuration.favoritesPortedToKAstats = true;
            }
        }
    }

    Kicker.RunnerModel {
        id: runnerModel
        appletInterface: kicker
        favoritesModel: rootModel.favoritesModel
        mergeResults: false
        // Plasma 5's OnzeMenu searched every runner enabled in KRunner's settings (its "extra
        // runners" option was hidden). Plasma 6 returns nothing for an empty list, so name every
        // standard runner, in Plasma 5's section order; RunnerModel drops the ones the user has
        // disabled in System Settings > Search > Plasma Search, and ids that aren't installed.
        runners: ["krunner_services",
                  "krunner_systemsettings",
                  "krunner_sessions",
                  "krunner_placesrunner",
                  "krunner_powerdevil",
                  "calculator",
                  "unitconverter",
                  "krunner_shell",
                  "krunner_bookmarksrunner",
                  "krunner_recentdocuments",
                  "locations",
                  "krunner_webshortcuts",
                  "windows",
                  "org.kde.activities2",
                  "browsertabs",
                  "browserhistory",
                  "krunner_katesessions",
                  "krunner_konsoleprofiles",
                  "krunner_kill",
                  "krunner_charrunner",
                  "krunner_colors",
                  "krunner_dictionary",
                  "krunner_spellcheck",
                  "krunner_keys",
                  "krunner_kwin",
                  "krunner_plasma-desktop",
                  "helprunner",
                  "org.kde.datetime",
                  "baloosearch",
                  "krunner_appstream"]
    }

    Kicker.DragHelper {
        id: dragHelper
    }

    Kicker.ProcessRunner {
        id: processRunner
    }

    Kicker.WindowSystem {
        id: windowSystem
    }

    Connections {
        target: Plasmoid.configuration
        function onHiddenApplicationsChanged() {
            rootModel.refresh(); // Force refresh on hidden
        }
    }

    KSvg.FrameSvgItem {
        id: highlightItemSvg
        visible: false
        imagePath: "widgets/viewitem"
        prefix: "hover"
    }

    KSvg.FrameSvgItem {
        id: panelSvg
        visible: false
        imagePath: "widgets/panel-background"
    }

    PlasmaComponents3.Label {
        id: toolTipDelegate

        width: contentWidth
        height: contentHeight

        property Item toolTip

        text: toolTip ? toolTip.text : ""
    }

    function resetDragSource() {
        dragSource = null;
    }

    function enableHideOnWindowDeactivate() {
        kicker.hideOnWindowDeactivate = true;
    }

    Component.onCompleted: {
        windowSystem.focusIn.connect(enableHideOnWindowDeactivate);
        dragHelper.dropped.connect(resetDragSource);
    }
}
