/*
 * Copyright (C) 2026 - BolideOS Contributors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.DBus 2.0
import "SyncSchedule.js" as SyncSchedule

// Scheduled sync: one row per radio. powerd turns the radio on at the
// chosen times; the radio switches itself off again once it has been idle.
Item {
    id: root

    property var schedules: ({})

    function rowTitle(radio) {
        var entry = schedules[radio]
        var minutes = entry ? entry.interval_minutes : 0
        //% "Off"
        var offText = qsTr("Off")
        var name = radio === "bluetooth"
            //% "Bluetooth"
            ? qsTr("Bluetooth")
            //% "Wi-Fi"
            : qsTr("Wi-Fi")
        return name + ": " + SyncSchedule.intervalText(minutes, offText)
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"

        signalsEnabled: true

        function handleError(error) {
            console.log("Sync schedule D-Bus error:", error)
        }

        function load() {
            typedCall("GetRadioSyncSchedule", [], function(result) {
                try {
                    root.schedules = JSON.parse(result)
                } catch (error) {
                    console.log("Sync schedule: invalid reply:", error)
                }
            }, handleError)
        }

        function radioSyncScheduleChanged() {
            load()
        }

        Component.onCompleted: load()
    }

    Component {
        id: editLayer
        SyncScheduleEditPage {}
    }

    SnapListView {
        id: syncList
        anchors {
            fill: parent
            topMargin: Dims.h(15)
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: DeviceSpecs.hasRoundScreen ? Dims.h(6) : Dims.h(3)
        }
        model: DeviceSpecs.hasWlan ? ["bluetooth", "wifi"] : ["bluetooth"]
        itemHeight: UiScale.controlPx(Dims.h(17))

        delegate: CompactListItem {
            title: root.rowTitle(modelData)
            iconName: modelData === "bluetooth"
                ? "ios-bluetooth-outline" : "ios-wifi-outline"
            highlight: ListView.isCurrentItem
            width: syncList.width
            height: Math.max(syncList.itemHeight, implicitHeight)

            onClicked: {
                syncList.currentIndex = index
                layerStack.push(editLayer, {radio: modelData})
            }
        }
    }

    PageTitle {
        //% "Scheduled sync"
        text: qsTr("Scheduled sync")
    }
}
