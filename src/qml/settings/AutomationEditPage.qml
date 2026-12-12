/*
 * Copyright (C) 2024 - AsteroidOS Contributors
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
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.DBus 2.0

Item {
    id: root

    property string profileId: ""
    property var profile: ({})
    property var automation: ({})

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"

        function handleError(error) {
            console.log("Automation Edit D-Bus error:", error)
        }

        function loadProfile() {
            typedCall("GetProfile", [{"type": "s", "value": profileId}], function(result) {
                var p = JSON.parse(result)
                profile = p
                automation = p.automation || {
                    "battery_rules": [],
                    "time_rules": [],
                    "workout_profiles": {}
                }
            }, handleError)
        }

        Component.onCompleted: {
            loadProfile()
        }
    }

    function saveAutomation() {
        profile.automation = automation
        var profileJson = JSON.stringify(profile)
        
        powerd.typedCall("UpdateProfile",
            [{"type": "s", "value": profileJson}],
            function(success) {
                if (success) {
                    layerStack.pop(root)
                }
            }, powerd.handleError)
    }

    Flickable {
        anchors {
            fill: parent
            topMargin: Dims.h(15)
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: Dims.h(3)
        }
        contentHeight: contentColumn.implicitHeight
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: contentColumn
            width: parent.width
            bottomPadding: DeviceSpecs.hasRoundScreen ? Dims.h(14) : Dims.h(8)
            spacing: 0

            Item {
                width: parent.width
                height: Dims.h(3)
            }

            AdaptiveLabel {
                width: parent.width
                height: Math.max(Dims.h(10), implicitHeight + Dims.h(2))
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                //% "Battery Rules"
                text: qsTr("Battery Rules")
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.8
            }

            RowSeparator {}

            AdaptiveLabel {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                //% "Switch profile when battery reaches threshold"
                text: qsTr("Battery Rules Desc")
                font.pixelSize: UiScale.textPx(Dims.l(3))
                font.family: UiScale.fontFamily || Theme.fontFamily
                color: "#80FFFFFF"
                wrapMode: Text.WordWrap
                padding: Dims.w(4)
            }

            Repeater {
                model: automation.battery_rules || []

                Column {
                    width: parent.width
                    spacing: 0

                    ListItem {
                        id: batteryRuleItem
                        height: Math.max(
                            UiScale.controlPx(Dims.h(15)), implicitHeight)
                        width: parent.width
                        title: modelData.threshold + "% → " + modelData.switch_to_profile
                        iconName: "ios-battery-charging"
                        labelFontSize: UiScale.textPx(Dims.l(9))
                    }

                    MouseArea {
                        anchors.fill: batteryRuleItem
                        onPressAndHold: {
                            deleteRuleRemorse.execute(batteryRuleItem, "", function() {
                                var rules = automation.battery_rules.slice()
                                rules.splice(index, 1)
                                automation.battery_rules = rules
                            })
                        }
                        onClicked: batteryRuleItem.clicked()
                    }

                    RemorseTimer {
                        id: deleteRuleRemorse
                    }

                    RowSeparator {}
                }
            }

            ListItem {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Add Battery Rule"
                title: qsTr("Add Battery Rule")
                iconName: "ios-add-circle-outline"
                labelFontSize: UiScale.textPx(Dims.l(9))
                enabled: false
                opacity: 0.5
            }

            RowSeparator {}

            Item {
                width: parent.width
                height: Dims.h(5)
            }

            AdaptiveLabel {
                width: parent.width
                height: Math.max(Dims.h(10), implicitHeight + Dims.h(2))
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                //% "Time Rules"
                text: qsTr("Time Rules")
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.8
            }

            RowSeparator {}

            AdaptiveLabel {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                //% "Switch profile during time window"
                text: qsTr("Time Rules Desc")
                font.pixelSize: UiScale.textPx(Dims.l(3))
                font.family: UiScale.fontFamily || Theme.fontFamily
                color: "#80FFFFFF"
                wrapMode: Text.WordWrap
                padding: Dims.w(4)
            }

            Repeater {
                model: automation.time_rules || []

                Column {
                    width: parent.width
                    spacing: 0

                    ListItem {
                        id: timeRuleItem
                        height: Math.max(
                            UiScale.controlPx(Dims.h(15)), implicitHeight)
                        width: parent.width
                        title: modelData.start + " - " + modelData.end + " → " + modelData.switch_to_profile
                        iconName: "ios-time-outline"
                        labelFontSize: UiScale.textPx(Dims.l(9))
                    }

                    MouseArea {
                        anchors.fill: timeRuleItem
                        onPressAndHold: {
                            deleteTimeRuleRemorse.execute(timeRuleItem, "", function() {
                                var rules = automation.time_rules.slice()
                                rules.splice(index, 1)
                                automation.time_rules = rules
                            })
                        }
                        onClicked: timeRuleItem.clicked()
                    }

                    RemorseTimer {
                        id: deleteTimeRuleRemorse
                    }

                    RowSeparator {}
                }
            }

            ListItem {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Add Time Rule"
                title: qsTr("Add Time Rule")
                iconName: "ios-add-circle-outline"
                labelFontSize: UiScale.textPx(Dims.l(9))
                enabled: false
                opacity: 0.5
            }

            RowSeparator {}

            Item {
                width: parent.width
                height: Dims.h(5)
            }

            AdaptiveLabel {
                width: parent.width
                height: Math.max(Dims.h(10), implicitHeight + Dims.h(2))
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                //% "Workout Profiles"
                text: qsTr("Workout Profiles")
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.8
            }

            RowSeparator {}

            AdaptiveLabel {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                //% "Assign profile for each workout type"
                text: qsTr("Workout Profiles Desc")
                font.pixelSize: UiScale.textPx(Dims.l(3))
                font.family: UiScale.fontFamily || Theme.fontFamily
                color: "#80FFFFFF"
                wrapMode: Text.WordWrap
                padding: Dims.w(4)
            }

            AdaptiveLabel {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                //% "Configure in Workout app settings"
                text: qsTr("Workout Configure In App")
                font.pixelSize: UiScale.textPx(Dims.l(3))
                font.family: UiScale.fontFamily || Theme.fontFamily
                color: "#80FFFFFF"
                wrapMode: Text.WordWrap
                padding: Dims.w(4)
            }

            RowSeparator {}

            Item {
                width: parent.width
                height: Dims.h(8)
            }

            Item {
                width: parent.width
                height: Math.max(
                    UiScale.controlPx(Dims.h(18)),
                    saveLabel.implicitHeight + Dims.h(8))

                IconButton {
                    anchors.centerIn: parent
                    width: parent.width * 0.8
                    height: Math.max(
                        UiScale.controlPx(Dims.h(15)), implicitHeight)
                    iconName: "ios-checkmark-circle-outline"
                    iconColor: "#4CAF50"

                    onClicked: saveAutomation()
                }

                AdaptiveLabel {
                    id: saveLabel
                    width: parent.width * 0.72
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    //% "Save"
                    text: qsTr("Save")
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }
            }

            Item {
                width: parent.width
                height: Dims.h(5)
            }
        }
    }

    PageTitle {
        //% "Automation"
        text: qsTr("Automation")
    }
}
