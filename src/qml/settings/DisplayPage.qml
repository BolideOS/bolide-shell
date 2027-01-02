/*
 * Copyright (C) 2026 - Timo Könnecke <github.com/moWerk>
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

import QtQuick 2.9
import QtQuick.Layouts 1.3
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.settings 1.0
import org.bolide.shellui 1.0
import org.nemomobile.systemsettings 1.0
import Nemo.Configuration 1.0
import Nemo.DBus 2.0

Item {
    id: root

    DisplaySettings { id: displaySettings }
    FontCatalog { id: fontCatalog }
    ConfigurationValue {
        id: bipLevel
        key: "/org/bolideos/settings/burn-in-protection-level"
        defaultValue: DeviceSpecs.needsBurnInProtection ? 1.0 : 0.0
    }

    // Default unchanged: off keeps showing the regular active watchface in
    // ambient mode, as today.
    ConfigurationValue {
        id: ambientUseCustomWatchface
        key: "/desktop/bolide/watchface/ambient-use-custom"
        defaultValue: false
    }

    property var bipLabels: [
        //% "Off"
        qsTr("Off"),
        //% "High"
        qsTr("High"),
        //% "Medium"
        qsTr("Medium"),
        //% "Low"
        qsTr("Low")
    ]

    property var bipValues: [0.0, 1.0, 0.5, 0.25]

    property real rowHeight: Math.max(
        Dims.h(18), UiScale.controlPx(44))
    // Not every backend can do always-on, or tilt and tap wake.
    readonly property bool inputPolicyEditable:
        powerdDisplay.serviceAvailable
        && powerdDisplay.stateKnown
        && powerdDisplay.inputPolicySupported
    readonly property bool wakeGesturesEditable:
        powerdDisplay.serviceAvailable
        && powerdDisplay.stateKnown
        && powerdDisplay.wakeGesturesSupported
    property var scaleValues: ["standard", "large", "extra-large"]
    property var scaleLabels: [
        qsTr("Standard"),
        qsTr("Large"),
        qsTr("Extra Large")
    ]
    readonly property var fontValues: [""].concat(fontCatalog.families)
    readonly property var fontLabels:
        [qsTr("System Default")].concat(fontCatalog.families)
    property var activeProfile: ({})
    property bool profileLoaded: false
    property string profileFault: ""

    function loadProfilePolicy() {
        profileLoaded = false
        profileFault = ""
        profileDbus.typedCall("GetActiveProfile", [], function(profileId) {
            profileDbus.typedCall("GetProfile",
                [{"type": "s", "value": profileId}],
                function(result) {
                    try {
                        activeProfile = JSON.parse(result)
                        profileLoaded = true
                    } catch (error) {
                        profileFault = qsTr("Invalid profile policy: %1").arg(error)
                    }
                }, function(error) {
                    profileFault = qsTr("Profile policy unavailable: %1").arg(error)
                })
        }, function(error) {
            profileFault = qsTr("Active profile unavailable: %1").arg(error)
        })
    }

    function profileState(enabled) {
        if (!profileLoaded)
            return qsTr("Profile state unavailable")
        if (enabled < 0)
            return qsTr("Profile state unavailable")
        return enabled > 0
            ? qsTr("Managed by the active profile: on")
            : qsTr("Managed by the active profile: off")
    }

    function ambientPolicyState() {
        if (!profileLoaded || !activeProfile.sensors
                || activeProfile.sensors.ambient_light === undefined)
            return -1
        return activeProfile.sensors.ambient_light === "off" ? 0 : 1
    }

    function booleanPolicyState(setting) {
        if (!profileLoaded || !activeProfile.system
                || activeProfile.system[setting] === undefined)
            return -1
        return activeProfile.system[setting] === true ? 1 : 0
    }

    DBusInterface {
        id: profileDbus
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function activeProfileChanged() {
            root.loadProfilePolicy()
        }
    }

    Flickable {
        objectName: "displayPreferencesFlickable"
        anchors {
            left: parent.left
            right: parent.right
            top: displayTitle.bottom
            bottom: parent.bottom
            bottomMargin: Dims.h(3)
        }
        contentHeight: contentColumn.implicitHeight + Dims.h(4)
        clip: true

        Column {
            id: contentColumn
            width: parent.width
            spacing: Dims.h(1)

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: profileFault !== ""
                text: profileFault
                color: Theme.healthBad
                font.pixelSize: UiScale.textPx(Dims.l(4))
                font.family: Theme.fontFamily
            }

            AdaptiveOptionCycler {
                objectName: "textSizeOption"
                width: parent.width
                height: Math.max(rowHeight, implicitHeight)
                text: qsTr("Text Size")
                valueArray: root.scaleValues
                displayArray: root.scaleLabels
                currentValue: UiScale.textSize
                onValueChanged: UiScale.setTextSize(value)
            }

            RowSeparator {}

            AdaptiveOptionCycler {
                objectName: "controlSizeOption"
                width: parent.width
                height: Math.max(rowHeight, implicitHeight)
                text: qsTr("Control Size")
                valueArray: root.scaleValues
                displayArray: root.scaleLabels
                currentValue: UiScale.controlSize
                onValueChanged: UiScale.setControlSize(value)
            }

            RowSeparator {}

            AdaptiveOptionCycler {
                objectName: "fontFamilyOption"
                width: parent.width
                height: Math.max(rowHeight, implicitHeight)
                text: qsTr("Font")
                valueArray: root.fontValues
                displayArray: root.fontLabels
                currentValue: UiScale.fontFamily
                onValueChanged: UiScale.setFontFamily(value)
            }

            AdaptiveLabel {
                width: parent.width * 0.86
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("Readable at every size.")
                color: Theme.textSecondary
                font.pixelSize: UiScale.textPx(Dims.l(4.2))
                font.family: Theme.fontFamily
            }

            RowSeparator {}

            AdaptiveLabel {
                id: brightnessLabel
                width: parent.width
                height: Math.max(
                    Dims.l(12), UiScale.textPx(Dims.l(6)) * 1.45)
                //% "Brightness"
                text: qsTr("Brightness")
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: Theme.fontFamily
                verticalAlignment: Text.AlignBottom
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }

            ThemedSlider {
                width: parent.width
                height: Math.max(rowHeight, implicitHeight)
                stepSize: 10
                min: 10
                value: displaySettings.brightness
                onValueEdited: displaySettings.brightness = value
            }

            RowSeparator {}

            AdaptiveLabeledSwitch {
                height: rowHeight
                width: parent.width
                enabled: false
                opacity: 0.65
                //% "Automatic brightness"
                text: qsTr("Ambient light (profile managed)")
                checked: ambientPolicyState() === 1
            }

            AdaptiveLabel {
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: profileState(ambientPolicyState())
                font.pixelSize: UiScale.textPx(Dims.l(4))
                font.family: Theme.fontFamily
                opacity: 0.65
            }

            RowSeparator {}

            AdaptiveLabeledSwitch {
                objectName: "alwaysOnDisplaySwitch"
                height: rowHeight
                width: parent.width
                enabled: root.inputPolicyEditable
                //% "Always on Display"
                text: qsTr("Always-on display")
                checked: powerdDisplay.stateKnown
                    && powerdDisplay.aodEnabled
                onToggled: {
                    if (enabled
                            && nextChecked !== powerdDisplay.aodEnabled)
                        powerdDisplay.setAodEnabled(nextChecked)
                }
            }

            AdaptiveLabel {
                objectName: "alwaysOnDisplayNote"
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: !powerdDisplay.stateKnown
                    ? qsTr("Always-on policy unavailable: %1").arg(
                        powerdDisplay.fault || powerdDisplay.stateStatus)
                    : (powerdDisplay.inputPolicySupported
                        ? qsTr("Uses more battery")
                        //% "Not supported on this watch"
                        : qsTr("Not supported on this watch"))
                color: powerdDisplay.stateKnown
                    ? Theme.textSecondary : Theme.healthBad
                font.pixelSize: UiScale.textPx(Dims.l(4))
                font.family: Theme.fontFamily
                opacity: 0.7
            }

            RowSeparator {}

            AdaptiveLabeledSwitch {
                objectName: "ambientUseCustomWatchfaceSwitch"
                height: rowHeight
                width: parent.width
                //% "Custom ambient watchface"
                text: qsTr("Custom ambient watch face")
                checked: ambientUseCustomWatchface.value
                onToggled: {
                    if (ambientUseCustomWatchface.value !== nextChecked)
                        ambientUseCustomWatchface.value = nextChecked
                }
            }

            AdaptiveActionButton {
                objectName: "ambientWatchfaceButton"
                width: parent.width
                height: Math.max(rowHeight, implicitHeight)
                //% "Select ambient watchface"
                text: qsTr("Ambient watch face")
                icon: "ios-arrow-dropright"
                opacity: ambientUseCustomWatchface.value ? 1.0 : 0.4
                enabled: ambientUseCustomWatchface.value
                onClicked: app.openPage("ambientwatchface")
            }

            RowSeparator {}

            AdaptiveOptionCycler {
                height: rowHeight
                width: parent.width
                visible: DeviceSpecs.needsBurnInProtection
                //% "Burn-in Protection"
                text: qsTr("Burn-in protection")
                valueArray: bipLabels
                currentValue: bipLabels[bipValues.indexOf(bipLevel.value)] || bipLabels[0]
                onValueChanged: bipLevel.value = bipValues[bipLabels.indexOf(value)]
            }

            RowSeparator {}

            AdaptiveLabeledSwitch {
                objectName: "tiltToWakeSwitch"
                height: rowHeight
                width: parent.width
                enabled: root.wakeGesturesEditable
                //% "Wake on tilt"
                text: qsTr("Wake on tilt")
                checked: powerdDisplay.stateKnown
                    && powerdDisplay.tiltEnabled
                onToggled: {
                    if (enabled
                            && nextChecked !== powerdDisplay.tiltEnabled)
                        powerdDisplay.setTiltEnabled(nextChecked)
                }
            }

            AdaptiveLabel {
                objectName: "tiltToWakeNote"
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: !powerdDisplay.stateKnown
                    ? qsTr("Tilt policy unavailable: %1").arg(
                        powerdDisplay.fault || powerdDisplay.stateStatus)
                    : (powerdDisplay.wakeGesturesSupported
                        ? qsTr("Lift your wrist to wake")
                        : qsTr("Not supported on this watch"))
                color: powerdDisplay.stateKnown
                    ? Theme.textSecondary : Theme.healthBad
                font.pixelSize: UiScale.textPx(Dims.l(4))
                font.family: Theme.fontFamily
                opacity: 0.7
            }

            RowSeparator {}

            AdaptiveLabeledSwitch {
                objectName: "tapToWakeSwitch"
                height: rowHeight
                width: parent.width
                enabled: root.wakeGesturesEditable
                //% "Wake on tap"
                text: qsTr("Wake on tap")
                checked: powerdDisplay.stateKnown
                    && powerdDisplay.tapEnabled
                onToggled: {
                    if (enabled
                            && nextChecked !== powerdDisplay.tapEnabled)
                        powerdDisplay.setTapEnabled(nextChecked)
                }
            }

            AdaptiveLabel {
                objectName: "tapToWakeNote"
                width: parent.width * 0.88
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: !powerdDisplay.stateKnown
                    ? qsTr("Tap policy unavailable: %1").arg(
                        powerdDisplay.fault || powerdDisplay.stateStatus)
                    : (powerdDisplay.wakeGesturesSupported
                        ? qsTr("Tap the dark screen to wake")
                        : qsTr("Not supported on this watch"))
                color: powerdDisplay.stateKnown
                    ? Theme.textSecondary : Theme.healthBad
                font.pixelSize: UiScale.textPx(Dims.l(4))
                font.family: Theme.fontFamily
                opacity: 0.7
            }

            RowSeparator {}

            PowerManagementLinkRow {
                width: parent.width
                section: "screen"
                //% "Screen timeout & wake settings"
                title: qsTr("Screen timeout & wake settings")
                //% "Battery"
                subtitle: qsTr("Battery")
            }
        }
    }

    PageTitle {
        id: displayTitle
        objectName: "displayPageTitle"
        text: qsTr("Display")
    }

    Component.onCompleted: loadProfilePolicy()
}

