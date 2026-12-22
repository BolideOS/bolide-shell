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
import "PowerManagementUi.js" as PowerManagementUi

// Edit one time of the Power Saver (bedtime) schedule: when the watch powers
// off ("bedtime") or when its timer wakes it again ("wake"). Same hour and
// minute pickers as RadioOffScheduleEditPage. The new time is sent to powerd
// as a partial SetBandSchedule update; the page only closes once powerd
// accepted it, and tells the user otherwise.
Item {
    id: root

    // "bedtime" or "wake"
    property string field: "bedtime"

    property bool saveFailed: false

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"

        function handleError(error) {
            console.log("Power Saver time edit D-Bus error:", error)
        }

        function load() {
            typedCall("GetBandSchedule", [], function(result) {
                var info = PowerManagementUi.bandInfoFromJson(result)
                if (!info) {
                    console.log("Power Saver time edit: invalid reply")
                    return
                }
                var minute = root.field === "wake"
                    ? info.wakeMinute : info.bedtimeMinute
                hourLV.currentIndex = Math.floor(minute / 60)
                minuteLV.currentIndex = minute % 60
            }, handleError)
        }

        function save() {
            var minute = hourLV.currentIndex * 60 + minuteLV.currentIndex
            var payload = PowerManagementUi.bandUpdateJson(
                root.field === "wake"
                    ? {"wake_minute": minute} : {"bedtime_minute": minute})
            root.saveFailed = false
            typedCall("SetBandSchedule",
                [{"type": "s", "value": payload}],
                function(accepted) {
                    if (accepted) {
                        layerStack.pop(root)
                    } else {
                        console.log("Power Saver time rejected by powerd")
                        root.saveFailed = true
                    }
                }, function(error) {
                    handleError(error)
                    root.saveFailed = true
                })
        }

        Component.onCompleted: load()
    }

    Row {
        id: selector
        objectName: "bandTimeSelector"
        anchors {
            left: parent.left
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(5) : 0
            right: parent.right
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(5) : 0
            top: title.bottom
            bottom: errorLabel.top
            bottomMargin: Dims.h(2)
        }

        CircularSpinner {
            id: hourLV
            objectName: "bandHourSpinner"
            height: parent.height
            width: parent.width * 0.5
            model: 24
            showSeparator: true
            delegate: SpinnerDelegate {
                text: ("0" + index).slice(-2)
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: Theme.fontFamily
            }
        }

        CircularSpinner {
            id: minuteLV
            objectName: "bandMinuteSpinner"
            height: parent.height
            width: parent.width * 0.5
            model: 60
        }
    }

    AdaptiveLabel {
        id: errorLabel
        objectName: "bandEditErrorLabel"
        anchors {
            left: parent.left
            right: parent.right
            bottom: confirmButton.top
            leftMargin: Dims.w(8)
            rightMargin: Dims.w(8)
            bottomMargin: root.saveFailed ? Dims.h(2) : 0
        }
        height: root.saveFailed ? implicitHeight : 0
        visible: root.saveFailed
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        //% "Could not save this time. Try another one."
        text: qsTr("Could not save this time. Try another one.")
        color: Theme.healthBad
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
    }

    IconButton {
        id: confirmButton
        objectName: "bandEditConfirmButton"
        width: UiScale.controlPx(64)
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
        text: root.field === "wake"
            //% "Wake-up time"
            ? qsTr("Wake-up time")
            //% "Bedtime"
            : qsTr("Bedtime")
    }
}
