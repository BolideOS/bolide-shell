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
import "BatteryUi.js" as BatteryUi

Item {
    id: root

    property string activeProfileId: ""
    property string listFault: ""

    ListModel {
        id: profilesModel
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"

        signalsEnabled: true

        function handleError(error) {
            console.log("Profile List D-Bus error:", error)
            listFault = qsTr("bolide-powerd error: %1").arg(error)
        }

        function loadData() {
            typedCall("GetActiveProfile", [], function(result) {
                activeProfileId = result
            }, handleError)

            typedCall("GetProfiles", [], function(result) {
                try {
                    var profiles = BatteryUi.profilesFromJson(result)
                    profilesModel.clear()
                    for (var i = 0; i < profiles.length; i++) {
                        profilesModel.append(profiles[i])
                    }
                    listFault = ""
                } catch (error) {
                    listFault = qsTr("Invalid profile list: %1").arg(error)
                }
            }, handleError)
        }

        function activeProfileChanged(newId) {
            activeProfileId = newId
        }

        function profilesChanged() {
            loadData()
        }

        Component.onCompleted: {
            loadData()
        }
    }

    Component {
        id: profileEditLayer
        ProfileEditPage {}
    }

    SnapListView {
        id: profileListView
        anchors {
            fill: parent
            topMargin: Dims.h(15)
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: listFaultLabel.visible
                ? listFaultLabel.implicitHeight + Dims.h(8)
                : (DeviceSpecs.hasRoundScreen ? Dims.h(6) : Dims.h(3))
        }
        model: profilesModel
        itemHeight: UiScale.controlPx(Dims.h(17))

        delegate: CompactListItem {
            title: model.name
            iconName: model.icon || "ios-battery-full"
            highlight: ListView.isCurrentItem
            width: profileListView.width
            height: Math.max(profileListView.itemHeight, implicitHeight)
            labelFontSize: UiScale.textPx(Dims.l(9))

            property bool isBuiltin: model.builtin === true

            onClicked: {
                profileListView.currentIndex = index
                layerStack.push(profileEditLayer, {profileId: model.id})
            }

            MouseArea {
                anchors.fill: parent
                onPressAndHold: {
                    if (!parent.isBuiltin) {
                        deleteRemorse.execute(parent, "", function() {
                            powerd.typedCall("DeleteProfile",
                                [{"type": "s", "value": model.id}],
                                function(success) {
                                    if (success) {
                                        powerd.loadData()
                                    }
                                }, powerd.handleError)
                        })
                    }
                }
                onClicked: parent.clicked()
            }

            RemorseTimer {
                id: deleteRemorse
            }
        }

        footer: CompactListItem {
            //% "Add New Profile"
            title: qsTr("Add New Profile")
            iconName: "ios-add-circle-outline"
            highlight: false
            width: profileListView.width
            height: Math.max(profileListView.itemHeight, implicitHeight)
            labelFontSize: UiScale.textPx(Dims.l(9))

            onClicked: {
                layerStack.push(profileEditLayer, {profileId: "", isNewProfile: true})
            }
        }

        Item {
            id: emptyState
            anchors.centerIn: parent
            width: parent.width * 0.8
            visible: profilesModel.count === 0

            Column {
                anchors.centerIn: parent
                spacing: Dims.h(3)
                width: parent.width

                AdaptiveLabel {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    //% "No profiles available"
                    text: qsTr("No Profiles")
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    wrapMode: Text.WordWrap
                }

                AdaptiveLabel {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    //% "Service may be unavailable"
                    text: qsTr("Service May Be Unavailable")
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    opacity: 0.6
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    AdaptiveLabel {
        id: listFaultLabel
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(8) : Dims.w(4)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(8) : Dims.w(4)
            bottomMargin: DeviceSpecs.hasRoundScreen ? Dims.h(7) : Dims.h(3)
        }
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        visible: listFault !== ""
        text: listFault
        color: Theme.healthBad
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: UiScale.fontFamily || Theme.fontFamily
    }

    PageTitle {
        //% "Profiles"
        text: qsTr("Profiles")
    }
}
