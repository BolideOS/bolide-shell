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
    property bool isNewProfile: false
    property var profileData: ({})
    property bool isLoading: true
    property bool isBuiltin: false

    property var sensorModeLabels: ({
        "off": qsTr("Off"),
        "low": qsTr("Low"),
        "medium": qsTr("Medium"),
        "high": qsTr("High"),
        "workout": qsTr("Workout"),
        "sleep_only": qsTr("Sleep Only"),
        "always": qsTr("Always"),
        "periodic": qsTr("Periodic"),
        "continuous": qsTr("Continuous"),
        "on_demand": qsTr("On Demand")
    })

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"

        function handleError(error) {
            console.log("Profile Edit D-Bus error:", error)
            isLoading = false
        }

        function loadProfile() {
            isLoading = true
            if (isNewProfile) {
                profileData = {
                    "id": "",
                    "name": qsTr("New Profile"),
                    "icon": "ios-battery-full",
                    "color": "#2196F3",
                    "sensors": {
                        "accelerometer": "medium",
                        "gyroscope": "medium",
                        "heart_rate": "medium",
                        "hrv": "sleep_only",
                        "spo2": "off",
                        "barometer": "low",
                        "compass": "on_demand",
                        "ambient_light": "low",
                        "gps": "off"
                    },
                    "sampling": {
                        "heart_rate": {
                            "mode": "profile"
                        },
                        "step_counter": {
                            "mode": "profile"
                        }
                    },
                    "features": {
                        "dedicated_step_counter": false
                    },
                    "radios": {
                        "ble": {
                            "state": "on",
                            "sync_mode": "interval",
                            "interval_hours": 2,
                            "disable_during_sleep": false
                        },
                        "wifi": {
                            "state": "off",
                            "sync_mode": "manual"
                        },
                        "lte": {
                            "state": "off"
                        },
                        "nfc": {
                            "state": "off"
                        }
                    },
                    "system": {
                        "background_sync": "when_radios_on",
                        "always_on_display": true,
                        "tilt_to_wake": true
                    },
                    "cpu": {
                        "governor": "auto",
                        "max_cores": 0,
                        "screen_boost": true
                    },
                    "processes": {
                        "audio_enabled": true,
                        "pulseaudio": "auto",
                        "btsyncd": "auto",
                        "mce": "auto"
                    },
                    "automation": {
                        "battery_rules": [],
                        "time_rules": [],
                        "workout_profiles": {}
                    }
                }
                isLoading = false
            } else {
                typedCall("GetProfile", [{"type": "s", "value": profileId}], function(result) {
                    profileData = JSON.parse(result)
                    isBuiltin = profileData.builtin === true
                    isLoading = false
                }, handleError)
            }
        }

        Component.onCompleted: {
            loadProfile()
        }
    }

    function persistProfile() {
        if (isLoading) return
        disableBelugaUnsupportedSensors()
        var profileJson = JSON.stringify(profileData)
        if (isNewProfile) {
            powerd.typedCall("AddProfile",
                [{"type": "s", "value": profileJson}],
                function(newId) {
                    if (newId) {
                        profileId = newId
                        isNewProfile = false
                        profileData.id = newId
                        profileData = profileData
                    }
                }, powerd.handleError)
        } else {
            powerd.typedCall("UpdateProfile",
                [{"type": "s", "value": profileJson}],
                function(success) {}, powerd.handleError)
        }
    }

    function updateSensor(sensorName, value) {
        if (!profileData.sensors) profileData.sensors = {}
        profileData.sensors[sensorName] = value
        profileData = profileData
        persistProfile()
    }

    function updateRadioState(radioName, state) {
        if (!profileData.radios) profileData.radios = {}
        if (!profileData.radios[radioName]) profileData.radios[radioName] = {}
        profileData.radios[radioName].state = state
        profileData = profileData
        persistProfile()
    }

    function updateRadioSyncMode(radioName, mode) {
        if (!profileData.radios) profileData.radios = {}
        if (!profileData.radios[radioName]) profileData.radios[radioName] = {}
        profileData.radios[radioName].sync_mode = mode
        profileData = profileData
        persistProfile()
    }

    function updateRadioInterval(radioName, interval) {
        if (!profileData.radios) profileData.radios = {}
        if (!profileData.radios[radioName]) profileData.radios[radioName] = {}
        profileData.radios[radioName].interval_hours = interval
        profileData = profileData
        persistProfile()
    }

    function updateRadioDisableSleep(radioName, disable) {
        if (!profileData.radios) profileData.radios = {}
        if (!profileData.radios[radioName]) profileData.radios[radioName] = {}
        profileData.radios[radioName].disable_during_sleep = disable
        profileData = profileData
        persistProfile()
    }

    function updateSystemSetting(setting, value) {
        if (!profileData.system) profileData.system = {}
        profileData.system[setting] = value
        profileData = profileData
        persistProfile()
    }

    function updateCpuSetting(setting, value) {
        if (!profileData.cpu) profileData.cpu = {}
        profileData.cpu[setting] = value
        profileData = profileData
        persistProfile()
    }

    function updateProcessSetting(setting, value) {
        if (!profileData.processes) profileData.processes = {}
        profileData.processes[setting] = value
        profileData = profileData
        persistProfile()
    }

    function saveProfile() {
        disableBelugaUnsupportedSensors()
        var profileJson = JSON.stringify(profileData)
        
        if (isNewProfile) {
            powerd.typedCall("AddProfile",
                [{"type": "s", "value": profileJson}],
                function(newId) {
                    if (newId) {
                        layerStack.pop(root)
                    }
                }, powerd.handleError)
        } else {
            powerd.typedCall("UpdateProfile",
                [{"type": "s", "value": profileJson}],
                function(success) {
                    if (success) {
                        layerStack.pop(root)
                    }
                }, powerd.handleError)
        }
    }

    function deleteProfile() {
        powerd.typedCall("DeleteProfile",
            [{"type": "s", "value": profileId}],
            function(success) {
                if (success) {
                    layerStack.pop(root)
                }
            }, powerd.handleError)
    }

    function disableBelugaUnsupportedSensors() {
        if (!profileData.sensors)
            profileData.sensors = {}
        profileData.sensors.hrv = "off"
        profileData.sensors.spo2 = "off"
        profileData = profileData
    }

    Component {
        id: automationEditLayer
        AutomationEditPage {
            profileId: root.profileId
        }
    }

    Item {
        anchors.fill: parent
        visible: isLoading

        AdaptiveLabel {
            anchors.centerIn: parent
            //% "Loading..."
            text: qsTr("Loading")
            font.pixelSize: UiScale.textPx(Dims.l(6))
            font.family: UiScale.fontFamily || Theme.fontFamily
            wrapMode: Text.WordWrap
            opacity: 0.6
        }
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
        visible: !isLoading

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
                //% "Sensors"
                text: qsTr("Sensors")
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.8
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Accelerometer"
                text: qsTr("Accelerometer")
                valueArray: ["off", "low", "medium", "high", "workout"]
                currentValue: profileData.sensors ? profileData.sensors.accelerometer : "medium"
                onValueChanged: {
                    currentValue = value
                    updateSensor("accelerometer", value)
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Gyroscope"
                text: qsTr("Gyroscope")
                valueArray: ["off", "low", "medium", "high", "workout"]
                currentValue: profileData.sensors ? profileData.sensors.gyroscope : "medium"
                onValueChanged: {
                    currentValue = value
                    updateSensor("gyroscope", value)
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Heart\nRate"
                text: qsTr("Heart Rate")
                valueArray: ["off", "low", "medium", "high", "workout"]
                currentValue: profileData.sensors ? profileData.sensors.heart_rate : "medium"
                onValueChanged: {
                    currentValue = value
                    updateSensor("heart_rate", value)
                }
            }

            RowSeparator {}

            AdaptiveLabel {
                height: Math.max(Dims.h(10), implicitHeight + Dims.h(2))
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                text: qsTr("HRV: not supported")
                font.pixelSize: UiScale.textPx(Dims.l(5))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.65
            }

            AdaptiveLabel {
                height: Math.max(Dims.h(10), implicitHeight + Dims.h(2))
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                text: qsTr("SpO2: not supported")
                font.pixelSize: UiScale.textPx(Dims.l(5))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.65
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Barometer"
                text: qsTr("Barometer")
                valueArray: ["off", "low", "high"]
                currentValue: profileData.sensors ? profileData.sensors.barometer : "low"
                onValueChanged: {
                    currentValue = value
                    updateSensor("barometer", value)
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Compass"
                text: qsTr("Compass")
                valueArray: ["off", "on_demand", "continuous"]
                currentValue: profileData.sensors ? profileData.sensors.compass : "on_demand"
                onValueChanged: {
                    currentValue = value
                    updateSensor("compass", value)
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Ambient\nLight"
                text: qsTr("Ambient Light")
                valueArray: ["off", "low", "high"]
                currentValue: profileData.sensors ? profileData.sensors.ambient_light : "low"
                onValueChanged: {
                    currentValue = value
                    updateSensor("ambient_light", value)
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "GPS"
                text: qsTr("GPS")
                valueArray: ["off", "periodic", "continuous"]
                currentValue: profileData.sensors ? profileData.sensors.gps : "off"
                onValueChanged: {
                    currentValue = value
                    updateSensor("gps", value)
                }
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
                //% "Radios"
                text: qsTr("Radios")
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.8
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Bluetooth"
                text: qsTr("Bluetooth")
                valueArray: ["off", "on"]
                currentValue: profileData.radios && profileData.radios.ble && profileData.radios.ble.state === "on" ? "on" : "off"
                onValueChanged: {
                    currentValue = value
                    updateRadioState("ble", value)
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                visible: !!(profileData.radios
                    && profileData.radios.ble
                    && profileData.radios.ble.state === "on")
                //% "BLE Sync"
                text: qsTr("BLE sync")
                valueArray: ["manual", "interval", "time_window"]
                currentValue: profileData.radios && profileData.radios.ble ? profileData.radios.ble.sync_mode : "interval"
                onValueChanged: {
                    currentValue = value
                    updateRadioSyncMode("ble", value)
                }
            }

            RowSeparator {
                visible: !!(profileData.radios
                    && profileData.radios.ble
                    && profileData.radios.ble.state === "on")
            }

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                visible: !!(profileData.radios
                    && profileData.radios.ble
                    && profileData.radios.ble.state === "on"
                    && profileData.radios.ble.sync_mode === "interval")
                //% "BLE\nInterval"
                text: qsTr("BLE interval")
                valueArray: ["1h", "5h", "10h", "24h"]
                currentValue: profileData.radios && profileData.radios.ble ? profileData.radios.ble.interval_hours + "h" : "5h"
                onValueChanged: {
                    currentValue = value
                    updateRadioInterval("ble", parseInt(value))
                }
            }

            RowSeparator {
                visible: !!(profileData.radios
                    && profileData.radios.ble
                    && profileData.radios.ble.state === "on"
                    && profileData.radios.ble.sync_mode === "interval")
            }

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                visible: !!(profileData.radios
                    && profileData.radios.ble
                    && profileData.radios.ble.state === "on"
                    && profileData.radios.ble.sync_mode === "interval")
                //% "Disable\nDuring Sleep"
                text: qsTr("Disable during sleep")
                valueArray: ["off", "on"]
                currentValue: profileData.radios && profileData.radios.ble && profileData.radios.ble.disable_during_sleep ? "on" : "off"
                onValueChanged: {
                    currentValue = value
                    updateRadioDisableSleep("ble", value === "on")
                }
            }

            RowSeparator {
                visible: !!(profileData.radios
                    && profileData.radios.ble
                    && profileData.radios.ble.state === "on"
                    && profileData.radios.ble.sync_mode === "interval")
            }

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Wi-Fi"
                text: qsTr("Wi-Fi")
                valueArray: ["off", "on"]
                currentValue: profileData.radios && profileData.radios.wifi && profileData.radios.wifi.state === "on" ? "on" : "off"
                onValueChanged: {
                    currentValue = value
                    updateRadioState("wifi", value)
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                visible: !!(profileData.radios
                    && profileData.radios.wifi
                    && profileData.radios.wifi.state === "on")
                //% "Wi-Fi\nSync"
                text: qsTr("Wi-Fi sync")
                valueArray: ["manual", "interval", "time_window"]
                currentValue: profileData.radios && profileData.radios.wifi ? profileData.radios.wifi.sync_mode : "manual"
                onValueChanged: {
                    currentValue = value
                    updateRadioSyncMode("wifi", value)
                }
            }

            RowSeparator {
                visible: !!(profileData.radios
                    && profileData.radios.wifi
                    && profileData.radios.wifi.state === "on")
            }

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
                //% "System"
                text: qsTr("System")
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.8
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Always-on\nDisplay"
                text: qsTr("Always On Display")
                valueArray: ["off", "on"]
                currentValue: profileData.system && profileData.system.always_on_display ? "on" : "off"
                onValueChanged: {
                    currentValue = value
                    updateSystemSetting("always_on_display", value === "on")
                }
            }

            RowSeparator {}

            // Where powerd keeps one tilt setting for the watch, it is on the
            // Display page and the profile's value has no effect.
            FillBarRow {
                visible: powerdDisplay.inputPolicySupported
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Tilt-to-wake"
                text: qsTr("Tilt to wake")
                valueArray: ["off", "on"]
                currentValue: profileData.system && profileData.system.tilt_to_wake ? "on" : "off"
                onValueChanged: {
                    currentValue = value
                    updateSystemSetting("tilt_to_wake", value === "on")
                }
            }

            RowSeparator { visible: powerdDisplay.inputPolicySupported }

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Background\nSync"
                text: qsTr("Background Sync")
                valueArray: ["auto", "when_radios_on", "off"]
                currentValue: profileData.system ? profileData.system.background_sync : "when_radios_on"
                onValueChanged: {
                    currentValue = value
                    updateSystemSetting("background_sync", value)
                }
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
                //% "CPU"
                text: qsTr("CPU")
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.8
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Governor"
                text: qsTr("CPU governor")
                valueArray: ["auto", "powersave", "schedutil", "ondemand", "performance"]
                currentValue: profileData.cpu ? profileData.cpu.governor : "auto"
                onValueChanged: {
                    currentValue = value
                    updateCpuSetting("governor", value)
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Max\nCores"
                text: qsTr("Max Cores")
                valueArray: ["auto", "1", "2", "3", "4"]
                currentValue: {
                    var v = profileData.cpu ? profileData.cpu.max_cores : 0
                    return v <= 0 ? "auto" : "" + v
                }
                onValueChanged: {
                    currentValue = value
                    updateCpuSetting("max_cores", value === "auto" ? 0 : parseInt(value))
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Screen\nBoost"
                text: qsTr("Screen Boost")
                valueArray: ["off", "on"]
                currentValue: profileData.cpu && profileData.cpu.screen_boost ? "on" : "off"
                onValueChanged: {
                    currentValue = value
                    updateCpuSetting("screen_boost", value === "on")
                }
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
                //% "Services"
                text: qsTr("Services")
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.8
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Audio\nModules"
                text: qsTr("Audio Modules")
                valueArray: ["off", "on"]
                currentValue: profileData.processes && profileData.processes.audio_enabled ? "on" : "off"
                onValueChanged: {
                    currentValue = value
                    updateProcessSetting("audio_enabled", value === "on")
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "PulseAudio"
                text: qsTr("PulseAudio")
                valueArray: ["auto", "started", "stopped"]
                currentValue: profileData.processes ? profileData.processes.pulseaudio : "auto"
                onValueChanged: {
                    currentValue = value
                    updateProcessSetting("pulseaudio", value)
                }
            }

            RowSeparator {}

            FillBarRow {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "BT Sync"
                text: qsTr("BT sync")
                valueArray: ["auto", "started", "stopped"]
                currentValue: profileData.processes ? profileData.processes.btsyncd : "auto"
                onValueChanged: {
                    currentValue = value
                    updateProcessSetting("btsyncd", value)
                }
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
                //% "Automation"
                text: qsTr("Automation")
                font.pixelSize: UiScale.textPx(Dims.l(6))
                font.family: UiScale.fontFamily || Theme.fontFamily
                opacity: 0.8
            }

            RowSeparator {}

            ListItem {
                height: Math.max(
                    UiScale.controlPx(Dims.h(15)), implicitHeight)
                width: parent.width
                //% "Battery / Time Rules"
                title: qsTr("Battery and time rules")
                iconName: "ios-cog-outline"
                
                onClicked: {
                    layerStack.push(automationEditLayer)
                }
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
                    deleteLabel.implicitHeight + Dims.h(8))
                visible: !isNewProfile && !isBuiltin

                IconButton {
                    anchors.centerIn: parent
                    width: parent.width * 0.8
                    height: Math.max(
                        UiScale.controlPx(Dims.h(15)), implicitHeight)
                    iconName: "ios-trash-outline"
                    iconColor: "#F44336"

                    onClicked: {
                        deleteRemorse.execute(this, "", function() {
                            deleteProfile()
                        })
                    }
                }

                AdaptiveLabel {
                    id: deleteLabel
                    width: parent.width * 0.72
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    //% "Delete Profile"
                    text: qsTr("Delete Profile")
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    color: "#F44336"
                }

                RemorseTimer {
                    id: deleteRemorse
                }
            }

            Item {
                width: parent.width
                height: Dims.h(5)
            }
        }
    }

    PageTitle {
        text: profileData.name || qsTr("Profiles")
    }
}
