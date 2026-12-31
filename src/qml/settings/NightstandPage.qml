/*
 * Copyright (C) 2023 - Timo Könnecke <github.com/eLtMosen>
 * Copyright (C) 2022 - Ed Beroset <github.com/beroset>
 * Copyright (C) 2020 - Darrel Griët <idanlcontact@gmail.com>
 * Copyright (C) 2015 - Florent Revest <revestflo@gmail.com>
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

import QtQuick 2.12
import QtQuick.Layouts 1.3
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.settings 1.0
import org.bolide.shellui 1.0
import Nemo.Configuration 1.0
import Nemo.DBus 2.0

Item {
    id: root

    property var activeProfile: ({})
    property bool profileLoaded: false
    property string profileFault: ""

    function loadProfilePolicy() {
        profileLoaded = false
        profileFault = ""
        powerd.typedCall("GetActiveProfile", [], function(profileId) {
            powerd.typedCall("GetProfile",
                [{"type": "s", "value": profileId}],
                function(result) {
                    try {
                        activeProfile = JSON.parse(result)
                        profileLoaded = true
                    } catch (error) {
                        profileFault = qsTr("Invalid active profile: %1").arg(error)
                    }
                }, function(error) {
                    profileFault = qsTr("Could not read active profile: %1").arg(error)
                })
        }, function(error) {
            profileFault = qsTr("Could not read active profile ID: %1").arg(error)
        })
    }

    function profileAodStatus() {
        if (!profileLoaded || !activeProfile.system
                || activeProfile.system.always_on_display === undefined)
            return qsTr("Active profile AOD state unavailable")
        return activeProfile.system.always_on_display === true
            ? qsTr("Active profile AOD is on")
            : qsTr("Active profile AOD is off")
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function activeProfileChanged() {
            root.loadProfilePolicy()
        }

        function profilesChanged() {
            root.loadProfilePolicy()
        }
    }

    ConfigurationValue {
        id: nightstandBrightness
        key: "/desktop/bolide/nightstand/brightness"
        defaultValue: 30
    }

    ConfigurationValue {
        id: nightstandDelay
        key: "/desktop/bolide/nightstand/delay"
        defaultValue: 5
    }

    ConfigurationValue {
        id: nightstandEnabled
        key: "/desktop/bolide/nightstand/enabled"
        defaultValue: true
    }

    ConfigurationValue {
        id: nightstandUseCustomWatchface
        key: "/desktop/bolide/nightstand/use-custom-watchface"
        defaultValue: false
    }

    ConfigurationValue {
        id: nightstandAlwaysOnDisplay
        key: "/desktop/bolide/nightstand/always-on-display"
        defaultValue: false
    }

    ConfigurationValue {
        id: nightstandAodOverrideActive
        key: "/desktop/bolide/nightstand/aod-override-active"
        defaultValue: false
    }

    ConfigurationValue {
        id: nightstandAodOverrideApplied
        key: "/desktop/bolide/nightstand/aod-override-applied"
        defaultValue: false
    }

    ConfigurationValue {
        id: nightstandAodOverrideFault
        key: "/desktop/bolide/nightstand/aod-override-fault"
        defaultValue: ""
    }

    ConfigurationValue {
        id: nightstandAodRetryRequest
        key: "/desktop/bolide/nightstand/aod-retry-request"
        defaultValue: 0
    }

    property real rowHeight: UiScale.controlPx(Dims.h(25))

    Flickable {
        anchors {
            left: parent.left
            right: parent.right
            top: pageTitle.bottom
            bottom: parent.bottom
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: Dims.h(3)
        }
        contentHeight: onOffSettings.implicitHeight
        contentWidth: width
        boundsBehavior: Flickable.DragOverBounds
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: onOffSettings
            width: parent.width
            bottomPadding: DeviceSpecs.hasRoundScreen ? Dims.h(14) : Dims.h(8)

            AdaptiveLabeledSwitch {
                //% "Enable"
                text: qsTr("Enable")
                width: parent.width
                height: Math.max(rowHeight, implicitHeight)
                checked: nightstandEnabled.value
                onToggled: {
                    if (nightstandEnabled.value !== nextChecked)
                        nightstandEnabled.value = nextChecked
                }
            }

            Column {
                width: parent.width
                opacity: nightstandEnabled.value ? 1.0 : 0.4
                enabled: nightstandEnabled.value

                Behavior on opacity {
                    NumberAnimation {
                        duration: 200;
                        easing.type: Easing.OutQuad
                    }
                }

                AdaptiveLabel {
                    //% "Brightness"
                    text: qsTr("Brightness")
                    width: parent.width
                    height: Math.max(
                        Dims.l(12), implicitHeight + Dims.h(2))
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    verticalAlignment: Text.AlignBottom
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }

                ThemedSlider {
                    width: parent.width
                    height: Math.max(rowHeight, implicitHeight)
                    stepSize: 10
                    min: 10
                    value: nightstandBrightness.value
                    onValueEdited: nightstandBrightness.value = value
                }

                AdaptiveLabel {
                    //% "Delay"
                    text: qsTr("Delay")
                    width: parent.width
                    height: Math.max(
                        Dims.l(12), implicitHeight + Dims.h(2))
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    verticalAlignment: Text.AlignBottom
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }

                ThemedSlider {
                    width: parent.width
                    height: Math.max(rowHeight, implicitHeight)
                    stepSize: 5
                    max: 30
                    unitMarker: "s"
                    value: nightstandDelay.value
                    onValueEdited: nightstandDelay.value = value
                }

                AdaptiveLabeledSwitch {
                    objectName: "nightstandAodSwitch"
                    height: Math.max(rowHeight, implicitHeight)
                    width: parent.width
                    text: qsTr("Always-on display while docked")
                    checked: nightstandAlwaysOnDisplay.value
                    // A watch whose display backend has no always-on mode
                    // can only turn this off.
                    enabled: powerdDisplay.inputPolicySupported
                        || nightstandAlwaysOnDisplay.value
                    onToggled: {
                        if (nightstandAlwaysOnDisplay.value !== nextChecked)
                            nightstandAlwaysOnDisplay.value = nextChecked
                    }
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: powerdDisplay.inputPolicySupported
                    text: profileAodStatus()
                    color: profileFault ? Theme.healthBad : Theme.textSecondary
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    opacity: 0.8
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: {
                        if (nightstandAodOverrideFault.value)
                            return qsTr("Nightstand AOD fault: %1")
                                .arg(nightstandAodOverrideFault.value)
                        if (nightstandAodOverrideActive.value
                                && !nightstandAodOverrideApplied.value)
                            return qsTr("Nightstand AOD is pending verification")
                        if (nightstandAodOverrideApplied.value)
                            return qsTr("Nightstand AOD is on")
                        if (nightstandAlwaysOnDisplay.value)
                            return qsTr("Nightstand AOD will be applied while docked")
                        if (!powerdDisplay.inputPolicySupported)
                            return qsTr("Not supported on this watch")
                        return qsTr("Nightstand AOD uses the active profile")
                    }
                    color: nightstandAodOverrideFault.value
                        ? Theme.healthBad : Theme.textSecondary
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    opacity: 0.75
                }

                AdaptiveActionButton {
                    width: parent.width
                    height: Math.max(rowHeight, implicitHeight)
                    visible: nightstandAodOverrideFault.value !== ""
                        || (nightstandAodOverrideActive.value
                            && !nightstandAodOverrideApplied.value)
                    text: qsTr("Retry Nightstand AOD")
                    icon: "ios-refresh"
                    onClicked: nightstandAodRetryRequest.value =
                        nightstandAodRetryRequest.value + 1
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: profileFault !== ""
                    text: profileFault
                    color: Theme.healthBad
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }
            }

            Item { width: parent.width; height: Dims.h(6) }

            AdaptiveLabeledSwitch {
                width: parent.width
                height: Math.max(rowHeight, implicitHeight)
                //% "Custom watchface"
                text: qsTr("Custom watchface")
                checked: nightstandUseCustomWatchface.value
                opacity: nightstandEnabled.value ? 1.0 : 0.4
                onToggled: {
                    if (nightstandUseCustomWatchface.value !== nextChecked)
                        nightstandUseCustomWatchface.value = nextChecked
                }
                enabled: nightstandEnabled.value
            }

            AdaptiveActionButton {
                width: parent.width
                height: Math.max(rowHeight, implicitHeight)
                //% "Select watchface"
                text: qsTr("Select watchface")
                icon: "ios-arrow-dropright"
                opacity: nightstandEnabled.value && nightstandUseCustomWatchface.value ? 1.0 : 0.4
                enabled: nightstandEnabled.value && nightstandUseCustomWatchface.value
                onClicked: app.openPage("nightstandwatchface")
            }

            Item { width: parent.width; height: Dims.l(10) }
        }
    }

    PageTitle {
        id: pageTitle
        text: qsTr("Nightstand")
    }

    Component.onCompleted: loadProfilePolicy()
}
