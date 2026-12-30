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
 */

/*
 * Battery — the one place for power settings. The hub shows the level and
 * the estimate with large rows into sub-pages; view "modes" holds the power
 * modes and view "health" the current state, battery health and history.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.DBus 2.0
import "BatteryUi.js" as BatteryUi
import "PowerManagementUi.js" as PowerManagementUi
import "SyncSchedule.js" as SyncSchedule

Item {
    id: root

    // "" is the hub; "modes" and "health" are its sub-pages.
    property string view: ""
    readonly property real rowHeight: UiScale.controlPx(Dims.h(19))

    property string activeProfileId: ""
    property var activeProfile: ({})
    property var healthSettings: ({})
    property var currentState: ({})
    property var batteryHistory: []
    property var batteryPrediction: BatteryUi.emptyBatteryPrediction()
    property var bandInfo: null

    property string profilesState: "loading"
    property string activeProfileState: "loading"
    property string healthSettingsState: "loading"
    property string currentStateLoadState: "loading"
    property string historyState: "loading"
    property string predictionState: "loading"
    property string bandState: "loading"

    property string profilesFault: ""
    property string activeProfileFault: ""
    property string healthSettingsFault: ""
    property string currentStateFault: ""
    property string historyFault: ""
    property string predictionFault: ""

    property int profileCount: 0
    property int profilesRequest: 0
    property int activeProfileRequest: 0
    property int healthSettingsRequest: 0
    property int currentStateRequest: 0
    property int historyRequest: 0
    property int predictionRequest: 0
    property int bandRequest: 0

    readonly property var batteryTelemetry:
        BatteryUi.batteryTelemetry(currentState)
    readonly property bool refreshing:
        profilesState === "loading"
        || activeProfileState === "loading"
        || currentStateLoadState === "loading"
        || historyState === "loading"
        || predictionState === "loading"

    Component {
        id: profileSelectorLayer
        ProfileSelectorPage {}
    }

    Component {
        id: profileListLayer
        ProfileListPage {}
    }

    Component {
        id: chargeLimitLayer
        ChargeLimitPage {}
    }

    function openSettings(key, properties) {
        app.openPageWithProperties(key, properties)
    }

    function bandModeLabel() {
        if (bandState === "loading")
            //% "Loading schedule"
            return qsTr("Loading schedule")
        if (!bandInfo || !bandInfo.available)
            //% "Not available on this build"
            return qsTr("Not available on this build")
        if (!bandInfo.enabled)
            //% "Off"
            return qsTr("Off")
        var times = SyncSchedule.clockText(bandInfo.bedtimeMinute) + "-"
            + SyncSchedule.clockText(bandInfo.wakeMinute)
        return bandInfo.heartRateSupported && bandInfo.heartRate
            //% "On %1, steps + heart rate"
            ? qsTr("On %1, steps + heart rate").arg(times)
            //% "On %1, steps only"
            : qsTr("On %1, steps only").arg(times)
    }

    function activeProfileLabel() {
        if (activeProfileState === "ready")
            return activeProfile.name
        if (activeProfileState === "loading")
            return qsTr("Loading active profile")
        return qsTr("Active profile unavailable")
    }

    function chargeLimitLabel() {
        if (currentStateLoadState === "loading")
            return qsTr("Loading charge limit")
        if (!batteryTelemetry.chargeLimitKnown)
            return qsTr("Charge limit unavailable")
        if (batteryTelemetry.chargingPaused)
            return qsTr("Charging paused at %1%")
                .arg(batteryTelemetry.chargeLimit)
        return batteryTelemetry.chargeLimit >= 100
            ? qsTr("Charge to full")
            : qsTr("Stops charging at %1%").arg(batteryTelemetry.chargeLimit)
    }

    function operationFault(operation, error) {
        return qsTr("%1 failed: %2").arg(operation).arg(error)
    }

    function durationLabel(hours) {
        if (!(hours > 0) || !isFinite(hours))
            return ""

        var totalMinutes = Math.max(1, Math.round(hours * 60))
        if (hours >= 48)
            return qsTr("%1 days").arg((hours / 24).toFixed(1))
        var wholeHours = Math.floor(totalMinutes / 60)
        var minutes = totalMinutes % 60
        if (wholeHours === 0)
            return qsTr("%1 min").arg(minutes)
        if (minutes === 0)
            return qsTr("%1 h").arg(wholeHours)
        return qsTr("%1 h %2 min").arg(wholeHours).arg(minutes)
    }

    function predictionLabel() {
        if (predictionState === "loading")
            return qsTr("Loading battery prediction")
        if (predictionState === "error")
            return qsTr("Battery prediction unavailable")

        var charging = batteryPrediction.charging === true
            || (batteryPrediction.charging === null
                && batteryTelemetry.chargingKnown
                && batteryTelemetry.charging)
        if (charging) {
            if (batteryPrediction.hoursToFull > 0)
                return qsTr("About %1 until full")
                    .arg(durationLabel(batteryPrediction.hoursToFull))
            return qsTr("Charging; time to full unavailable")
        }

        // A drain estimate is meaningless while external power is connected.
        if (batteryTelemetry.chargerConnected)
            return qsTr("Running on charger power")

        if (batteryPrediction.hoursRemaining > 0) {
            var result = qsTr("About %1 remaining")
                .arg(durationLabel(batteryPrediction.hoursRemaining))
            if (batteryPrediction.drainRatePerHour > 0) {
                result += qsTr(" at %1%/h")
                    .arg(batteryPrediction.drainRatePerHour.toFixed(1))
            }
            if (batteryPrediction.confidence
                    && batteryPrediction.confidence !== "unavailable") {
                result += qsTr(" (%1 confidence)")
                    .arg(batteryPrediction.confidence)
            }
            return result
        }
        return qsTr("Battery prediction unavailable from bolide-powerd")
    }

    function batteryStatusLabel() {
        if (currentStateLoadState === "loading")
            return qsTr("Loading current battery state")
        if (currentStateLoadState === "error"
                || !batteryTelemetry.levelKnown) {
            return qsTr("Battery level unavailable")
        }

        var result = batteryTelemetry.level + "%"
        if (batteryTelemetry.chargingPaused)
            return result + qsTr(" | charging paused")
        if (batteryTelemetry.chargingKnown && batteryTelemetry.charging)
            result += qsTr(" charging")
        if (batteryTelemetry.chargerConnectedKnown) {
            result += batteryTelemetry.chargerConnected
                ? qsTr(" | charger connected")
                : qsTr(" | charger disconnected")
        } else {
            result += qsTr(" | charger state unavailable")
        }
        return result
    }

    function profilesLabel() {
        if (profilesState === "loading")
            return qsTr("Loading profiles")
        if (profilesState === "error")
            return qsTr("Profiles unavailable")
        if (profilesState === "empty")
            return qsTr("No installed profiles")
        return qsTr("%1 installed profiles").arg(profileCount)
    }

    function historyStatusLabel() {
        if (historyState === "loading")
            return qsTr("Loading battery history")
        if (historyState === "error")
            return qsTr("Battery history unavailable: %1").arg(historyFault)
        if (historyState === "empty")
            return qsTr("No recorded battery history")
        return qsTr("%1 persisted observations").arg(batteryHistory.length)
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function loadProfiles() {
            var request = ++profilesRequest
            profilesState = "loading"
            profilesFault = ""
            profileCount = 0
            typedCall("GetProfiles", [], function(result) {
                if (request !== profilesRequest)
                    return
                try {
                    var profiles = BatteryUi.profilesFromJson(result)
                    profileCount = profiles.length
                    profilesState = profiles.length > 0
                        ? "ready" : "empty"
                } catch (error) {
                    profilesState = "error"
                    profilesFault = qsTr("Invalid profile list: %1").arg(error)
                }
            }, function(error) {
                if (request !== profilesRequest)
                    return
                profilesState = "error"
                profilesFault = operationFault(qsTr("GetProfiles"), error)
            })
        }

        function loadActiveProfile() {
            var request = ++activeProfileRequest
            activeProfileState = "loading"
            activeProfileFault = ""
            activeProfileId = ""
            activeProfile = ({})
            typedCall("GetActiveProfile", [], function(profileId) {
                if (request !== activeProfileRequest)
                    return
                activeProfileId = String(profileId || "")
                if (!activeProfileId) {
                    activeProfileState = "empty"
                    activeProfileFault = qsTr(
                        "bolide-powerd returned no active profile")
                    return
                }

                typedCall("GetProfile",
                    [{"type": "s", "value": activeProfileId}],
                    function(result) {
                        if (request !== activeProfileRequest)
                            return
                        try {
                            activeProfile = BatteryUi.profileFromJson(result)
                            activeProfileState = "ready"
                        } catch (error) {
                            activeProfile = ({})
                            activeProfileState = "error"
                            activeProfileFault =
                                qsTr("Invalid active profile: %1").arg(error)
                        }
                    }, function(error) {
                        if (request !== activeProfileRequest)
                            return
                        activeProfileState = "error"
                        activeProfileFault =
                            operationFault(qsTr("GetProfile"), error)
                    })
            }, function(error) {
                if (request !== activeProfileRequest)
                    return
                activeProfileState = "error"
                activeProfileFault =
                    operationFault(qsTr("GetActiveProfile"), error)
            })
        }

        function loadHealthSettings() {
            var request = ++healthSettingsRequest
            healthSettingsState = "loading"
            healthSettingsFault = ""
            typedCall("GetHealthSettings", [], function(result) {
                if (request !== healthSettingsRequest)
                    return
                try {
                    healthSettings = BatteryUi.settingsFromJson(result)
                    healthSettingsState = "ready"
                } catch (error) {
                    healthSettingsState = "error"
                    healthSettingsFault =
                        qsTr("Invalid health settings: %1").arg(error)
                }
            }, function(error) {
                if (request !== healthSettingsRequest)
                    return
                healthSettingsState = "error"
                healthSettingsFault =
                    operationFault(qsTr("GetHealthSettings"), error)
            })
        }

        function loadCurrentState() {
            var request = ++currentStateRequest
            currentStateLoadState = "loading"
            currentStateFault = ""
            currentState = ({})
            typedCall("GetCurrentState", [], function(result) {
                if (request !== currentStateRequest)
                    return
                try {
                    currentState = BatteryUi.currentStateFromJson(result)
                    currentStateLoadState = "ready"
                } catch (error) {
                    currentState = ({})
                    currentStateLoadState = "error"
                    currentStateFault =
                        qsTr("Invalid current state: %1").arg(error)
                }
            }, function(error) {
                if (request !== currentStateRequest)
                    return
                currentStateLoadState = "error"
                currentStateFault =
                    operationFault(qsTr("GetCurrentState"), error)
            })
        }

        function loadBatteryHistory() {
            var request = ++historyRequest
            historyState = "loading"
            historyFault = ""
            batteryHistory = []
            typedCall("GetBatteryHistory",
                [{"type": "i", "value": 168}],
                function(result) {
                    if (request !== historyRequest)
                        return
                    try {
                        batteryHistory =
                            BatteryUi.batteryHistoryFromJson(result)
                        historyState = batteryHistory.length > 0
                            ? "ready" : "empty"
                    } catch (error) {
                        batteryHistory = []
                        historyState = "error"
                        historyFault =
                            qsTr("Invalid daemon reply: %1").arg(error)
                    }
                }, function(error) {
                    if (request !== historyRequest)
                        return
                    batteryHistory = []
                    historyState = "error"
                    historyFault =
                        operationFault(qsTr("GetBatteryHistory"), error)
                })
        }

        function loadBatteryPrediction() {
            var request = ++predictionRequest
            predictionState = "loading"
            predictionFault = ""
            batteryPrediction = BatteryUi.emptyBatteryPrediction()
            typedCall("GetBatteryPrediction", [], function(result) {
                if (request !== predictionRequest)
                    return
                try {
                    batteryPrediction =
                        BatteryUi.batteryPredictionFromJson(result)
                    predictionState = "ready"
                } catch (error) {
                    batteryPrediction = BatteryUi.emptyBatteryPrediction()
                    predictionState = "error"
                    predictionFault =
                        qsTr("Invalid daemon reply: %1").arg(error)
                }
            }, function(error) {
                if (request !== predictionRequest)
                    return
                batteryPrediction = BatteryUi.emptyBatteryPrediction()
                predictionState = "error"
                predictionFault =
                    operationFault(qsTr("GetBatteryPrediction"), error)
            })
        }

        function loadBandSchedule() {
            var request = ++bandRequest
            typedCall("GetBandSchedule", [], function(result) {
                if (request !== bandRequest)
                    return
                bandInfo = PowerManagementUi.bandInfoFromJson(result)
                bandState = "ready"
            }, function(error) {
                if (request !== bandRequest)
                    return
                // An older powerd has no GetBandSchedule at all.
                console.log("BAND mode schedule D-Bus error:", error)
                bandInfo = null
                bandState = "ready"
            })
        }

        function refreshBattery() {
            loadCurrentState()
            loadBatteryHistory()
            loadBatteryPrediction()
        }

        function refresh() {
            loadProfiles()
            loadActiveProfile()
            loadHealthSettings()
            loadBandSchedule()
            refreshBattery()
        }

        function activeProfileChanged(newId) {
            activeProfileId = String(newId || "")
            loadActiveProfile()
            loadCurrentState()
        }

        function profilesChanged() {
            loadProfiles()
            loadActiveProfile()
        }

        function batteryLevelChanged() {
            refreshBattery()
        }

        function batteryHealthChanged() {
            loadCurrentState()
            loadBatteryPrediction()
        }

        function healthSettingsChanged() {
            loadHealthSettings()
        }

        function bandScheduleChanged() {
            loadBandSchedule()
        }

        function chargeLimitChanged() {
            loadCurrentState()
        }

        function workoutStarted() {
            loadCurrentState()
        }

        function workoutStopped() {
            loadCurrentState()
        }

        Component.onCompleted: refresh()
    }

    Flickable {
        objectName: "batteryManagerScroll"
        anchors {
            top: batteryTitle.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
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

            // ───── Hub ─────
            Column {
                objectName: "batteryHubView"
                width: parent.width
                spacing: Dims.h(1.5)
                visible: root.view === ""

                AdaptiveLabel {
                    objectName: "batteryHubStatus"
                    width: parent.width * 0.9
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: batteryStatusLabel()
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: predictionLabel()
                    color: predictionState === "error"
                        ? Theme.healthBad : Theme.textSecondary
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }

                RowSeparator {}

                CompactListItem {
                    objectName: "batteryHubModes"
                    width: parent.width
                    height: Math.max(root.rowHeight, implicitHeight)
                    //% "Full mode"
                    title: qsTr("Full mode")
                    subtitle: root.activeProfileLabel()
                    iconName: "ios-flash-outline"
                    highlight: false
                    onClicked: root.openSettings("powermanager",
                                                 {"view": "modes"})
                }

                CompactListItem {
                    objectName: "batteryHubLowPower"
                    width: parent.width
                    height: Math.max(root.rowHeight, implicitHeight)
                    //% "BAND mode"
                    title: qsTr("BAND mode")
                    subtitle: root.bandModeLabel()
                    iconName: "ios-moon-outline"
                    highlight: false
                    onClicked: root.openSettings("powermanagement",
                                                 {"highlightSection": "sleep"})
                }

                CompactListItem {
                    objectName: "batteryHubWorkouts"
                    width: parent.width
                    height: Math.max(root.rowHeight, implicitHeight)
                    //% "Workouts"
                    title: qsTr("Workouts")
                    //% "Sensors and GPS for each workout"
                    subtitle: qsTr("Sensors and GPS for each workout")
                    iconName: "ios-walk"
                    highlight: false
                    onClicked: root.openSettings("workoutpower")
                }

                RowSeparator {}

                CompactListItem {
                    objectName: "batteryHubChargeLimit"
                    width: parent.width
                    height: Math.max(root.rowHeight, implicitHeight)
                    title: qsTr("Charge limit")
                    subtitle: chargeLimitLabel()
                    iconName: "ios-battery-charging"
                    highlight: false
                    onClicked: layerStack.push(chargeLimitLayer)
                }

                CompactListItem {
                    objectName: "batteryHubHealth"
                    width: parent.width
                    height: Math.max(root.rowHeight, implicitHeight)
                    //% "Health & history"
                    title: qsTr("Health & history")
                    //% "Battery wear and the last 7 days"
                    subtitle: qsTr("Battery wear and the last 7 days")
                    iconName: "ios-pulse-outline"
                    highlight: false
                    onClicked: root.openSettings("powermanager",
                                                 {"view": "health"})
                }
            }

            // ───── Full mode ─────
            Column {
                objectName: "batteryModesView"
                width: parent.width
                spacing: Dims.h(1.5)
                visible: root.view === "modes"

                AdaptiveLabel {
                    objectName: "fullModeIntro"
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    //% "When the watch is fully on."
                    text: qsTr("When the watch is fully on.")
                    color: Theme.textSecondary
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }

                MouseArea {
                    id: profileSelector
                    width: parent.width
                    height: Math.max(
                        UiScale.controlPx(Dims.h(15)), profileCard.height)
                    enabled: activeProfileState === "ready"
                    onClicked: layerStack.push(profileSelectorLayer)

                    Rectangle {
                        id: profileCard
                        width: parent.width - Dims.w(4)
                        height: profileCardColumn.implicitHeight + Dims.h(4)
                        anchors.horizontalCenter: parent.horizontalCenter
                        radius: 4
                        color: "transparent"
                        border.color: Theme.graphBorderColor
                        border.width: 1

                        Column {
                            id: profileCardColumn
                            width: parent.width - Dims.w(4)
                            anchors.centerIn: parent
                            spacing: Dims.h(1)

                            AdaptiveLabel {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                text: qsTr("Power profile")
                                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                                font.family: UiScale.fontFamily || Theme.fontFamily
                                opacity: 0.6
                            }

                            Flow {
                                id: profileIdentity
                                width: parent.width
                                spacing: Dims.w(3)
                                layoutDirection: root.LayoutMirroring.enabled
                                    ? Qt.RightToLeft : Qt.LeftToRight
                                property bool stackIdentity:
                                    width < profileIcon.width + spacing
                                        + UiScale.textPx(Dims.l(40))

                                Icon {
                                    id: profileIcon
                                    name: activeProfile.icon || "ios-battery-full"
                                    width: UiScale.textPx(Dims.l(8))
                                    height: width
                                    visible: activeProfileState === "ready"
                                }

                                AdaptiveLabel {
                                    width: profileIdentity.stackIdentity
                                        ? profileIdentity.width
                                        : profileIdentity.width
                                            - profileIcon.width
                                            - profileIdentity.spacing
                                    text: root.activeProfileLabel()
                                    font.pixelSize: UiScale.textPx(Dims.l(5))
                                    font.family: UiScale.fontFamily || Theme.fontFamily
                                    wrapMode: Text.WordWrap
                                    horizontalAlignment:
                                        root.LayoutMirroring.enabled
                                            ? Text.AlignRight : Text.AlignLeft
                                }
                            }

                            AdaptiveLabel {
                                objectName: "activeProfileDescription"
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                visible: activeProfileState === "ready"
                                    && text !== ""
                                text: activeProfile.description
                                    || BatteryUi.profilePolicySummary(
                                        activeProfile,
                                        healthSettingsState === "ready"
                                            ? healthSettings : null)
                                font.pixelSize: UiScale.textPx(Dims.l(3.8))
                                font.family: UiScale.fontFamily || Theme.fontFamily
                                opacity: 0.75
                            }
                        }
                    }
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: activeProfileFault !== ""
                    text: activeProfileFault
                    color: Theme.healthBad
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: healthSettingsState === "error"
                    text: healthSettingsFault
                    color: Theme.healthWarn
                    font.pixelSize: UiScale.textPx(Dims.l(3.8))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }

                CompactListItem {
                    width: parent.width
                    height: Math.max(root.rowHeight, implicitHeight)
                    objectName: "batteryEditProfiles"
                    //% "Edit profiles"
                    title: qsTr("Edit profiles")
                    subtitle: profilesLabel()
                    iconName: "ios-settings-outline"
                    highlight: false
                    onClicked: layerStack.push(profileListLayer)
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: profilesFault !== ""
                    text: profilesFault
                    color: Theme.healthBad
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }

                RowSeparator {}

                CompactListItem {
                    objectName: "batteryHubScreen"
                    width: parent.width
                    height: Math.max(root.rowHeight, implicitHeight)
                    title: qsTr("Screen")
                    //% "Timeout, wake on tilt, always-on"
                    subtitle: qsTr("Timeout, wake on tilt, always-on")
                    iconName: "ios-display-outline"
                    highlight: false
                    onClicked: root.openSettings("powermanagement",
                                                 {"highlightSection": "screen"})
                }

                CompactListItem {
                    objectName: "batteryHubRadios"
                    width: parent.width
                    height: Math.max(root.rowHeight, implicitHeight)
                    title: qsTr("Radios & sync")
                    //% "Off schedules and sync"
                    subtitle: qsTr("Off schedules and sync")
                    iconName: "ios-bluetooth-outline"
                    highlight: false
                    onClicked: root.openSettings("powermanagement",
                                                 {"highlightSection": "bluetooth"})
                }
            }

            // ───── Health & history ─────
            Column {
                objectName: "batteryHealthView"
                width: parent.width
                spacing: Dims.h(1.5)
                visible: root.view === "health"

                AdaptiveLabel {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: qsTr("Current state")
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                AdaptiveLabel {
                    width: parent.width * 0.9
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: batteryStatusLabel()
                    font.pixelSize: UiScale.textPx(Dims.l(5))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: currentStateFault !== ""
                    text: currentStateFault
                    color: Theme.healthBad
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: currentStateLoadState === "ready"
                    text: BatteryUi.workoutSummary(currentState)
                    color: currentState.workout_active === true
                        ? Theme.healthGood : Theme.textSecondary
                    font.pixelSize: UiScale.textPx(Dims.l(4.5))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: currentStateLoadState === "ready"
                    text: BatteryUi.batteryProvenance(currentState)
                    font.pixelSize: UiScale.textPx(Dims.l(4.5))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }

                RowSeparator {}

                AdaptiveLabel {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: qsTr("Battery health")
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                AdaptiveLabel {
                    objectName: "batteryHealthPercent"
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: batteryTelemetry.healthPercentKnown
                        ? Math.round(batteryTelemetry.healthPercent) + "%"
                        : "--"
                    color: !batteryTelemetry.healthPercentKnown
                        ? Theme.textSecondary
                        : batteryTelemetry.healthPercent >= 80
                        ? Theme.healthGood
                        : batteryTelemetry.healthPercent >= 60
                        ? Theme.healthWarn : Theme.healthBad
                    font.pixelSize: UiScale.textPx(Dims.l(9))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    width: parent.width * 0.7
                    height: Math.max(4, Dims.h(1.8))
                    anchors.horizontalCenter: parent.horizontalCenter
                    radius: height / 2
                    color: Theme.graphBorderColor
                    visible: batteryTelemetry.healthPercentKnown

                    Rectangle {
                        width: parent.width * Math.max(
                            0, Math.min(1, batteryTelemetry.healthPercent / 100))
                        height: parent.height
                        radius: parent.radius
                        color: batteryTelemetry.healthPercent >= 80
                            ? Theme.healthGood
                            : batteryTelemetry.healthPercent >= 60
                            ? Theme.healthWarn : Theme.healthBad
                    }
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: {
                        if (currentStateLoadState === "loading")
                            return qsTr("Loading battery health")
                        if (currentStateLoadState === "error")
                            return qsTr("Battery health unavailable")
                        if (!batteryTelemetry.learnedCapacityKnown
                                || !batteryTelemetry.designCapacityKnown) {
                            return qsTr("Capacity estimate unavailable")
                        }
                        return batteryTelemetry.learnedCapacityMah
                            + " / " + batteryTelemetry.designCapacityMah
                            + " mAh | " + qsTr("confidence: %1")
                                .arg(batteryTelemetry.healthConfidence)
                    }
                    font.pixelSize: UiScale.textPx(Dims.l(4.2))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    opacity: 0.8
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: currentStateLoadState === "loading"
                        ? qsTr("Loading cycle count")
                        : currentStateLoadState === "error"
                        ? qsTr("Cycle count unavailable")
                        : batteryTelemetry.cycleCountKnown
                        ? qsTr("%1 charge cycles reported")
                            .arg(batteryTelemetry.cycleCount)
                        : qsTr("Cycle count unavailable")
                    font.pixelSize: UiScale.textPx(Dims.l(4.2))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    opacity: 0.7
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: qsTr(
                        "Values are reported by bolide-powerd; no battery-life qualification is claimed")
                    font.pixelSize: UiScale.textPx(Dims.l(3.6))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    opacity: 0.55
                }

                RowSeparator {}

                AdaptiveLabel {
                    objectName: "batteryHistoryHeading"
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: qsTr("Battery history")
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                AdaptiveLabel {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: qsTr("Last 7 days from bolide-powerd")
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    opacity: 0.65
                }

                Item {
                    width: parent.width
                    height: Dims.h(45)

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: Dims.w(2)
                        anchors.rightMargin: Dims.w(2)
                        radius: 4
                        color: "transparent"
                        border.color: Theme.graphBorderColor
                        border.width: 1

                        BatteryHistoryGraph {
                            objectName: "batteryManagerHistoryGraph"
                            anchors.fill: parent
                            anchors.margins: 1
                            historyData: batteryHistory
                            currentLevel: batteryTelemetry.levelKnown
                                ? batteryTelemetry.level : -1
                            isCharging: batteryTelemetry.chargingKnown
                                && batteryTelemetry.charging
                            predictionData: batteryPrediction
                        }

                        AdaptiveLabel {
                            anchors.centerIn: parent
                            visible: historyState !== "ready"
                            width: parent.width * 0.82
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: historyStatusLabel()
                            color: historyState === "error"
                                ? Theme.healthBad : Theme.textSecondary
                            font.pixelSize: UiScale.textPx(Dims.l(4.8))
                            font.family: UiScale.fontFamily || Theme.fontFamily
                        }
                    }
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: historyState === "ready"
                    text: historyStatusLabel()
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    opacity: 0.65
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: predictionLabel()
                    color: predictionState === "error"
                        ? Theme.healthBad : Theme.textPrimary
                    font.pixelSize: UiScale.textPx(Dims.l(5))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                AdaptiveLabel {
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: predictionFault !== ""
                    text: predictionFault
                    color: Theme.healthBad
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: UiScale.fontFamily || Theme.fontFamily
                }

                RowSeparator {}

                AdaptiveActionButton {
                    width: parent.width
                    height: Math.max(
                        UiScale.controlPx(Dims.h(14)), implicitHeight)
                    text: refreshing ? qsTr("Refreshing") : qsTr("Refresh")
                    icon: "ios-refresh"
                    onClicked: powerd.refresh()
                }
            }
        }
    }

    PageTitle {
        id: batteryTitle
        text: root.view === "modes" ? qsTr("Full mode")
            : root.view === "health" ? qsTr("Health & history")
            : qsTr("Battery")
    }
}
