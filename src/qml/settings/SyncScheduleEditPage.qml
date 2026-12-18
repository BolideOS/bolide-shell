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

// Edit one radio's schedule: how often (Off ... 24 h), then the time of day
// the first sync starts. Later syncs follow at that interval, so "24 h" is
// once a day at the chosen time. Start time is always 24 h.
Item {
    id: root

    property string radio: "bluetooth"

    //% "Off"
    readonly property string offText: qsTr("Off")

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"

        function handleError(error) {
            console.log("Sync schedule edit D-Bus error:", error)
        }

        function load() {
            typedCall("GetRadioSyncSchedule", [], function(result) {
                var entry
                try {
                    entry = JSON.parse(result)[root.radio]
                } catch (error) {
                    console.log("Sync schedule edit: invalid reply:", error)
                }
                if (!entry)
                    return
                var index = SyncSchedule.indexOfInterval(entry.interval_minutes)
                intervalLV.currentIndex = index
                intervalLV.positionViewAtIndex(index, ListView.Center)
                hourLV.currentIndex = Math.floor(entry.start_minute / 60)
                minuteLV.currentIndex = entry.start_minute % 60
            }, handleError)
        }

        function save() {
            var minutes = SyncSchedule.intervals[intervalLV.currentIndex]
            var start = hourLV.currentIndex * 60 + minuteLV.currentIndex
            typedCall("SetRadioSyncSchedule",
                [{"type": "s", "value": root.radio},
                 {"type": "i", "value": minutes},
                 {"type": "i", "value": start}],
                function(accepted) {
                    if (accepted)
                        layerStack.pop(root)
                    else
                        console.log("Sync schedule rejected by powerd")
                }, handleError)
        }

        Component.onCompleted: load()
    }

    Row {
        id: selector
        anchors {
            left: parent.left
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(5) : 0
            right: parent.right
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(5) : 0
            top: title.bottom
            bottom: confirmButton.top
            bottomMargin: Dims.h(3)
        }

        Spinner {
            id: intervalLV
            height: parent.height
            width: parent.width * 0.4
            model: SyncSchedule.intervals.length
            delegate: SpinnerDelegate {
                text: SyncSchedule.intervalText(SyncSchedule.intervals[index], root.offText)
                font.pixelSize: UiScale.textPx(Dims.l(5))
                font.family: Theme.fontFamily
            }
        }

        CircularSpinner {
            id: hourLV
            height: parent.height
            width: parent.width * 0.3
            model: 24
            showSeparator: true
            opacity: intervalLV.currentIndex === 0 ? 0.35 : 1
            delegate: SpinnerDelegate {
                text: ("0" + index).slice(-2)
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: Theme.fontFamily
            }
        }

        CircularSpinner {
            id: minuteLV
            height: parent.height
            width: parent.width * 0.3
            model: 60
            opacity: intervalLV.currentIndex === 0 ? 0.35 : 1
        }
    }

    IconButton {
        id: confirmButton
        width: UiScale.controlPx(44)
        height: width
        iconName: "ios-checkmark-circle-outline"
        anchors {
            bottom: parent.bottom
            horizontalCenter: parent.horizontalCenter
            bottomMargin: Dims.iconButtonMargin
        }

        onClicked: powerd.save()
    }

    PageTitle {
        id: title
        text: root.radio === "bluetooth"
            //% "Bluetooth"
            ? qsTr("Bluetooth")
            //% "Wi-Fi"
            : qsTr("Wi-Fi")
    }
}
