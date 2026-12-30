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

// Choose the power profile of one workout type (see WorkoutPowerPage).
Item {
    id: root
    objectName: "workoutProfileChoicePage"

    property string workoutType: ""
    property string title: ""
    property var choices: []
    property string currentId: ""
    property bool saving: false
    property string fault: ""

    function describe(choice) {
        if (choice.description !== "")
            return choice.description
        var heartRate = choice.heartRateMs > 0
            //: %1 is an interval like "1 s" or "10 min"
            //% "Heart rate every %1"
            ? qsTr("Heart rate every %1")
                .arg(PowerManagementUi.timeoutLabel(choice.heartRateMs))
            //% "No heart rate"
            : qsTr("No heart rate")
        var gps = choice.gpsMs > 0
            //% "GPS every %1"
            ? qsTr("GPS every %1")
                .arg(PowerManagementUi.timeoutLabel(choice.gpsMs))
            //% "no GPS"
            : qsTr("no GPS")
        //% "%1, %2"
        return qsTr("%1, %2").arg(heartRate).arg(gps)
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"

        function save(id) {
            if (root.saving)
                return
            if (id === root.currentId) {
                layerStack.pop(root)
                return
            }
            root.saving = true
            root.fault = ""
            typedCall("SetWorkoutProfile",
                [{"type": "s", "value": root.workoutType},
                 {"type": "s", "value": id}],
                function(accepted) {
                    root.saving = false
                    if (accepted)
                        layerStack.pop(root)
                    else
                        //% "Can't change this during a workout"
                        root.fault = qsTr("Can't change this during a workout")
                }, function(error) {
                    console.log("SetWorkoutProfile failed:", error)
                    root.saving = false
                    //% "Couldn't save"
                    root.fault = qsTr("Couldn't save")
                })
        }
    }

    Flickable {
        objectName: "workoutChoiceFlickable"
        anchors {
            top: pageTitle.bottom
            left: parent.left
            right: parent.right
            bottom: faultLabel.top
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
        }
        contentHeight: contentColumn.implicitHeight
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: contentColumn
            width: parent.width
            spacing: Dims.h(1.5)
            bottomPadding: DeviceSpecs.hasRoundScreen ? Dims.h(14) : Dims.h(8)

            Repeater {
                model: root.choices

                delegate: CompactListItem {
                    objectName: "workoutChoice_" + modelData.id
                    width: contentColumn.width
                    height: Math.max(
                        UiScale.controlPx(Dims.h(19)), implicitHeight)
                    title: modelData.name
                    subtitle: root.describe(modelData)
                    subtitleLines: 5
                    iconName: modelData.id === root.currentId
                        ? "ios-radio-button-on" : "ios-radio-button-off"
                    highlight: modelData.id === root.currentId
                    onClicked: powerd.save(modelData.id)
                }
            }
        }
    }

    AdaptiveLabel {
        id: faultLabel
        objectName: "workoutChoiceError"
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: Dims.w(6)
            rightMargin: Dims.w(6)
            bottomMargin: visible ? Dims.h(3) : 0
        }
        height: visible ? implicitHeight : 0
        visible: root.fault !== ""
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: root.fault
        color: Theme.healthBad
        font.pixelSize: UiScale.textPx(Dims.l(4.5))
        font.family: Theme.fontFamily
    }

    PageTitle {
        id: pageTitle
        text: root.title
    }
}
