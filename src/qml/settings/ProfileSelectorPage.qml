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
    property string pendingProfileId: ""
    property string profileIdBeforeActivation: ""
    property string observedActiveProfileId: ""
    property bool activationUnconfirmed: false
    property string activationFault: ""
    property int activationGeneration: 0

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
            console.log("Profile Selector D-Bus error:", error)
            activationFault = qsTr("Power service error: %1").arg(error)
        }

        function loadData() {
            typedCall("GetActiveProfile", [], function(result) {
                if (pendingProfileId) {
                    var readback = BatteryUi.profileReadbackResult(
                        pendingProfileId, result)
                    activeProfileId = readback.activeProfileId
                    pendingProfileId = readback.pendingProfileId
                    activationUnconfirmed = readback.unconfirmed
                    activationFault = readback.fault
                    ++activationGeneration
                    if (readback.confirmed)
                        layerStack.pop(root)
                } else {
                    activeProfileId = result
                }
            }, handleError)

            typedCall("GetProfiles", [], function(result) {
                try {
                    var profiles = BatteryUi.profilesFromJson(result)
                    var everyday = ["week", "steps_only", "time_only", "workout"]
                    profiles = profiles.map(function(profile, index) {
                        var rank = everyday.indexOf(profile.id)
                        return {
                            profile: profile,
                            key: (rank < 0 ? everyday.length : rank) * 1000 + index
                        }
                    }).sort(function(a, b) { return a.key - b.key })
                        .map(function(entry) { return entry.profile })
                    profilesModel.clear()
                    for (var i = 0; i < profiles.length; i++) {
                        profiles[i].description = String(
                            profiles[i].description || profiles[i].desc || "")
                        profilesModel.append(profiles[i])
                    }
                } catch (error) {
                    activationFault = qsTr("Invalid profile list: %1").arg(error)
                }
            }, handleError)
        }

        function activateProfile(profileId) {
            if (pendingProfileId)
                return
            var generation = ++activationGeneration
            profileIdBeforeActivation = activeProfileId
            observedActiveProfileId = ""
            pendingProfileId = profileId
            activationUnconfirmed = false
            activationFault = ""
            typedCall("SetActiveProfile",
                [{"type": "s", "value": profileId}],
                function(success) {
                    if (generation !== activationGeneration)
                        return
                    if (success !== true) {
                        var failure = BatteryUi.profileActivationResult(
                            profileIdBeforeActivation, profileId, false)
                        activeProfileId = failure.activeProfileId
                        pendingProfileId = failure.pendingProfileId
                        activationUnconfirmed = false
                        activationFault = failure.fault
                        return
                    }

                    typedCall("GetActiveProfile", [], function(appliedId) {
                        if (generation !== activationGeneration)
                            return
                        var readback = BatteryUi.profileReadbackResult(
                            profileId, appliedId)
                        activeProfileId = readback.activeProfileId
                        pendingProfileId = readback.pendingProfileId
                        activationUnconfirmed = readback.unconfirmed
                        activationFault = readback.fault
                        if (!readback.unconfirmed)
                            ++activationGeneration
                        if (readback.confirmed)
                            layerStack.pop(root)
                    }, function(error) {
                        if (generation !== activationGeneration)
                            return
                        var unconfirmed = BatteryUi.profileUnconfirmedResult(
                            profileId, observedActiveProfileId === profileId,
                            qsTr("Profile activation write succeeded, but confirmation failed: %1").arg(error))
                        activeProfileId = unconfirmed.activeProfileId
                        pendingProfileId = unconfirmed.pendingProfileId
                        activationUnconfirmed = unconfirmed.unconfirmed
                        activationFault = unconfirmed.fault
                        if (unconfirmed.confirmed)
                            layerStack.pop(root)
                    })
                }, function(error) {
                    if (generation !== activationGeneration)
                        return
                    var unconfirmed = BatteryUi.profileUnconfirmedResult(
                        profileId, observedActiveProfileId === profileId,
                        qsTr("Profile activation outcome is unconfirmed: %1").arg(error))
                    activeProfileId = unconfirmed.activeProfileId
                    pendingProfileId = unconfirmed.pendingProfileId
                    activationUnconfirmed = unconfirmed.unconfirmed
                    activationFault = unconfirmed.fault
                    if (unconfirmed.confirmed)
                        layerStack.pop(root)
                })
        }

        function verifyPendingActivation() {
            if (!pendingProfileId)
                return
            var generation = activationGeneration
            var intended = pendingProfileId
            activationFault = qsTr("Verifying intended profile %1").arg(intended)
            typedCall("GetActiveProfile", [], function(appliedId) {
                if (generation !== activationGeneration)
                    return
                var readback = BatteryUi.profileReadbackResult(
                    intended, appliedId)
                activeProfileId = readback.activeProfileId
                pendingProfileId = readback.pendingProfileId
                activationUnconfirmed = readback.unconfirmed
                activationFault = readback.fault
                if (!readback.unconfirmed)
                    ++activationGeneration
                if (readback.confirmed) {
                    layerStack.pop(root)
                }
            }, function(error) {
                if (generation !== activationGeneration)
                    return
                activeProfileId = ""
                activationUnconfirmed = true
                activationFault = qsTr("Profile verification failed: %1").arg(error)
            })
        }

        function cancelPendingActivation() {
            if (!pendingProfileId)
                return
            ++activationGeneration
            pendingProfileId = ""
            activationUnconfirmed = false
            activationFault = ""
            activeProfileId = ""
            var generation = activationGeneration
            typedCall("GetActiveProfile", [], function(appliedId) {
                if (generation !== activationGeneration)
                    return
                activeProfileId = appliedId || ""
            }, function(error) {
                if (generation !== activationGeneration)
                    return
                activationFault = qsTr("Could not reconcile active profile: %1").arg(error)
            })
        }

        function activeProfileChanged(newId) {
            observedActiveProfileId = newId
            if (!newId)
                return

            if (pendingProfileId) {
                var result = BatteryUi.profileReadbackResult(
                    pendingProfileId, newId)
                activeProfileId = result.activeProfileId
                pendingProfileId = result.pendingProfileId
                activationUnconfirmed = result.unconfirmed
                activationFault = result.fault
                ++activationGeneration
                if (result.confirmed)
                    layerStack.pop(root)
                return
            }

            activeProfileId = newId
        }

        function profilesChanged() {
            loadData()
        }

        Component.onCompleted: {
            loadData()
        }
    }

    SnapListView {
        id: profileListView
        anchors {
            fill: parent
            topMargin: Dims.h(15)
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin:
                (activationActions.visible
                    ? activationActions.implicitHeight + Dims.h(2) : 0)
                + (activationFaultLabel.visible
                    ? activationFaultLabel.implicitHeight + Dims.h(2) : 0)
                + (DeviceSpecs.hasRoundScreen ? Dims.h(7) : Dims.h(3))
        }
        model: profilesModel
        itemHeight: Math.max(
            UiScale.controlPx(Dims.h(19)),
            UiScale.textPx(Dims.l(5.5))
                + UiScale.textPx(Dims.l(3.8)) * 2 + Dims.h(5))

        delegate: CompactListItem {
            title: model.name
            subtitle: model.id === pendingProfileId
                ? "" : (model.description || "")
            iconName: model.icon || "ios-battery-full"
            highlight: model.id === activeProfileId
            enabled: pendingProfileId === ""
            width: profileListView.width
            height: Math.max(profileListView.itemHeight, implicitHeight)

            onClicked: {
                powerd.activateProfile(model.id)
            }

            AdaptiveLabel {
                width: parent.width * 0.82
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    bottom: parent.bottom
                    bottomMargin: Dims.h(1)
                }
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: model.id === pendingProfileId
                text: qsTr("Intended profile: unconfirmed")
                color: Theme.healthWarn
                font.pixelSize: UiScale.textPx(Dims.l(3.5))
                font.family: UiScale.fontFamily || Theme.fontFamily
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
        id: activationFaultLabel
        anchors {
            left: parent.left
            right: parent.right
            bottom: activationActions.top
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(8) : Dims.w(4)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(8) : Dims.w(4)
            bottomMargin: Dims.h(1.5)
        }
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        visible: activationFault !== ""
        text: activationFault
        color: Theme.healthBad
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: UiScale.fontFamily || Theme.fontFamily
    }

    Column {
        id: activationActions
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: DeviceSpecs.hasRoundScreen ? Dims.h(7) : Dims.h(3)
        }
        visible: pendingProfileId !== ""
        height: visible ? implicitHeight : 0
        spacing: Dims.h(0.5)

        AdaptiveActionButton {
            width: parent.width
            height: Math.max(
                UiScale.controlPx(Dims.h(13)), implicitHeight)
            visible: pendingProfileId !== ""
            text: qsTr("Verify profile activation")
            icon: "ios-refresh"
            onClicked: powerd.verifyPendingActivation()
        }

        AdaptiveActionButton {
            id: activationCancel
            width: parent.width
            height: Math.max(
                UiScale.controlPx(Dims.h(13)), implicitHeight)
            visible: pendingProfileId !== ""
            text: qsTr("Cancel pending profile")
            icon: "ios-close"
            onClicked: powerd.cancelPendingActivation()
        }
    }

    PageTitle {
        //% "Power profile"
        text: qsTr("Power profile")
    }
}
