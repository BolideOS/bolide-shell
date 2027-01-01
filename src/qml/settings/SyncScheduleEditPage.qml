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

// Edit one radio's schedule: how often (Off ... 24 h, or Instant for
// Bluetooth), then the time of day the first sync starts. Later syncs follow
// at that interval, so "24 h" is once a day at the chosen time. Off and Instant
// have no start time. It is always 24 h.
Item {
    id: root

    property string radio: "bluetooth"

    //% "Off"
    readonly property string offText: qsTr("Off")
    property var choices: SyncSchedule.syncChoices(radio, 0)
    readonly property int minutes: choices[intervalLV.currentIndex]
    readonly property bool timed: minutes > 0
    property bool notSaved: false

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"

        function handleError(error) {
            console.log("Sync schedule edit D-Bus error:", error)
        }

        function refuse(error) {
            handleError(error)
            root.notSaved = true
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
                root.choices = SyncSchedule.syncChoices(
                    root.radio, entry.interval_minutes)
                var index = Math.max(
                    0, root.choices.indexOf(entry.interval_minutes))
                intervalLV.currentIndex = index
                intervalLV.positionViewAtIndex(index, ListView.Center)
                hourLV.currentIndex = Math.floor(entry.start_minute / 60)
                minuteLV.currentIndex = entry.start_minute % 60
            }, handleError)
        }

        function save() {
            root.notSaved = false
            var start = hourLV.currentIndex * 60 + minuteLV.currentIndex
            typedCall("SetRadioSyncSchedule",
                [{"type": "s", "value": root.radio},
                 {"type": "i", "value": root.minutes},
                 {"type": "i", "value": start}],
                function(accepted) {
                    if (accepted)
                        layerStack.pop(root)
                    else
                        refuse("rejected by powerd")
                }, refuse)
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
            bottom: error.visible ? error.top : confirmButton.top
            bottomMargin: Dims.h(3)
        }

        Spinner {
            id: intervalLV
            objectName: "syncIntervalSpinner"
            height: parent.height
            width: parent.width * 0.4
            model: root.choices.length
            delegate: SpinnerDelegate {
                text: SyncSchedule.intervalText(
                    root.choices[index], root.offText, qsTr("Instant"))
                font.pixelSize: UiScale.textPx(Dims.l(5))
                font.family: Theme.fontFamily
            }
        }

        CircularSpinner {
            id: hourLV
            objectName: "syncHourSpinner"
            height: parent.height
            width: parent.width * 0.3
            model: 24
            showSeparator: true
            opacity: root.timed ? 1 : 0
            enabled: root.timed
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
            opacity: root.timed ? 1 : 0
            enabled: root.timed
        }
    }

    AdaptiveLabel {
        objectName: "syncInstantNote"
        visible: root.minutes === SyncSchedule.instant
        anchors {
            right: selector.right
            verticalCenter: selector.verticalCenter
        }
        width: selector.width * 0.56
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: qsTr("Stays connected. Uses more battery.")
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4.5))
        font.family: Theme.fontFamily
    }

    AdaptiveLabel {
        id: error
        objectName: "syncScheduleError"
        visible: root.notSaved
        anchors {
            bottom: confirmButton.top
            horizontalCenter: parent.horizontalCenter
        }
        width: parent.width * 0.8
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: qsTr("Not saved. Try again.")
        color: Theme.textAccent
        font.pixelSize: UiScale.textPx(Dims.l(4.5))
        font.family: Theme.fontFamily
    }

    IconButton {
        id: confirmButton
        objectName: "syncScheduleConfirm"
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
            ? qsTr("Phone sync")
            //% "Wi-Fi"
            : qsTr("Wi-Fi")
    }
}
