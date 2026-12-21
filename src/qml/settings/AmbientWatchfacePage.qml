/*
 * Copyright (C) 2022 - Timo Könnecke <github.com/eLtMosen>
 *               2022 - Darrel Griët <dgriet@gmail.com>
 *               2015 - Florent Revest <revestflo@gmail.com>
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 */

import QtQuick 2.9
import QtGraphicalEffects 1.0
import Qt.labs.folderlistmodel 2.1
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import Nemo.Configuration 1.0
import Nemo.Time 1.0
import "../Wallpaper.js" as Wallpaper

// Picks the face shown in ambient/low-power mode while worn (displayAmbient),
// independent of the regular active watchface and of the Nightstand (docked)
// custom watchface. Low Power (023-lowpower.qml) is the intended choice.
Item {

    property alias displayAmbient: compositor.displayAmbient
    property string assetPath: "file:///usr/share/bolide-launcher/"
    property alias watchface: watchfaceAmbientSource.value

    ConfigurationValue {
        id: watchfaceAmbientSource
        key: "/desktop/bolide/watchface/ambient"
        defaultValue: assetPath + "watchfaces/023-lowpower.qml"
    }

    ConfigurationValue {
        id: wallpaperSource
        key: "/desktop/bolide/background-filename"
        defaultValue: Wallpaper.defaultSource(Wallpaper.shellRoot)
    }

    ConfigurationValue {
        id: use12H
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }

    QtObject {
        id: compositor
        property bool displayAmbient: false
    }

    WatchfaceSelector {
        nightstand: true
        anchors.fill: parent
    }
}
