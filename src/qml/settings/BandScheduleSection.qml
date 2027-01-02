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

/*
 * BAND mode: status, schedule, sensors and "start now" for powerd's BAND
 * schedule (the watch powers off at the start time and an RTC timer wakes it
 * at the end time). Lives in the sleep group of the Power management page and
 * owns its own D-Bus connection, like the schedule edit pages do.
 *
 * Everything is driven by powerd's GetBandSchedule reply. If powerd lacks the
 * method (an older build), the reply is garbled, or powerd reports the
 * feature unavailable, every control stays disabled and the section says
 * "Not available on this build" instead of offering a dead control. Rows only
 * ever show what powerd stores, never an unconfirmed choice.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.DBus 2.0
import "SyncSchedule.js" as SyncSchedule
import "PowerManagementUi.js" as PowerManagementUi

Column {
    id: root
    objectName: "bandScheduleSection"
    spacing: Dims.h(1.5)

    readonly property real rowHeight: UiScale.controlPx(Dims.h(19))

    // Normalised GetBandSchedule reply (PowerManagementUi.bandInfoFromJson),
    // or null while loading and whenever powerd cannot answer.
    property var info: null
    property bool loaded: false
    property int loadRequest: 0
    // "schedule" or "sensors" after powerd did not store a change.
    property string saveFault: ""

    readonly property bool available: info !== null && info.available === true
    readonly property bool heartRateSupported:
        available && info.heartRateSupported === true
    readonly property bool heartRateOn:
        heartRateSupported && info.heartRate === true
    // An older powerd leaves the lift of a wrist to the MCU.
    readonly property bool tiltToWakeSupported:
        available && info.tiltToWakeSupported === true

    onVisibleChanged: {
        if (visible && loaded) {
            saveFault = ""
            powerd.load()
        }
    }
    readonly property var status: PowerManagementUi.bandStatus(
        info, Math.floor(Date.now() / 1000))
    readonly property var lastNight: PowerManagementUi.bandLast(info)
    readonly property var estimate: info
        ? PowerManagementUi.bandEstimate(info.estimateMin, info.estimateMax)
        : ({"kind": "none"})

    function clockOrBlank(minute) {
        return info ? SyncSchedule.clockText(minute) : "--:--"
    }

    function chooseHeartRate(value) {
        if (value !== heartRateOn)
            powerd.update({"heart_rate": value})
    }

    function toneColor(tone) {
        return tone === "bad" ? Theme.healthBad
            : (tone === "warn" ? Theme.healthWarn : Theme.textPrimary)
    }

    function statusText(s) {
        switch (s.id) {
        case "next":
            switch (s.day) {
            case "tonight":
                //: %1 and %2 are times like "23:00" and "07:00"
                //% "Next: starts at %1 (tonight), ends by %2"
                return qsTr("Next: starts at %1 (tonight), ends by %2")
                    .arg(s.bedtime).arg(s.wake)
            case "today":
                //% "Next: starts at %1 (today), ends by %2"
                return qsTr("Next: starts at %1 (today), ends by %2")
                    .arg(s.bedtime).arg(s.wake)
            case "tomorrow":
                //% "Next: starts at %1 (tomorrow), ends by %2"
                return qsTr("Next: starts at %1 (tomorrow), ends by %2")
                    .arg(s.bedtime).arg(s.wake)
            }
            //% "Next: starts at %1, ends by %2"
            return qsTr("Next: starts at %1, ends by %2")
                .arg(s.bedtime).arg(s.wake)
        case "waiting":
            if (s.reason === "screen")
                //% "Waiting for the screen to turn off"
                return qsTr("Waiting for the screen to turn off")
            if (s.reason === "activity")
                //% "Waiting for a running activity to finish"
                return qsTr("Waiting for a running activity to finish")
            //% "Waiting for the watch to be idle"
            return qsTr("Waiting for the watch to be idle")
        case "entering":
            //% "Powering off now"
            return qsTr("Powering off now")
        case "failed":
            if (s.detail !== "")
                //% "BAND mode failed: %1"
                return qsTr("BAND mode failed: %1").arg(s.detail)
            //% "BAND mode failed to start"
            return qsTr("BAND mode failed to start")
        case "skipped":
            return skippedText(s)
        }
        return ""
    }

    function skippedText(s) {
        switch (s.reason) {
        case "charger":
            //% "Skipped while charging"
            return qsTr("Skipped while charging")
        case "battery_low":
            if (s.minBatteryPercent > 0)
                //% "Skipped: battery is below %1%"
                return qsTr("Skipped: battery is below %1%")
                    .arg(s.minBatteryPercent)
            //% "Skipped: battery is too low"
            return qsTr("Skipped: battery is too low")
        case "alarm_soon":
            //% "Skipped: an alarm is due soon"
            return qsTr("Skipped: an alarm is due soon")
        case "rtc_invalid":
            //% "Unavailable: the watch clock is not set"
            return qsTr("Unavailable: the watch clock is not set")
        case "helper_missing":
            //% "Unavailable: the power-off helper is missing"
            return qsTr("Unavailable: the power-off helper is missing")
        case "exit_hook_missing":
            //% "Unavailable: the restart hook is missing"
            return qsTr("Unavailable: the restart hook is missing")
        case "window_too_short":
            //% "Skipped: start and end are too close together"
            return qsTr("Skipped: start and end are too close together")
        case "suppressed":
            //% "Skipped until the next start"
            return qsTr("Skipped until the next start")
        }
        //% "Skipped"
        return qsTr("Skipped")
    }

    function lastText(last) {
        var text
        switch (last.id) {
        case "timer":
            //% "Last: woke by timer at %1"
            text = qsTr("Last: woke by timer at %1")
            break
        case "key":
            // powerd records only the planned wake, so early exits have no time.
            //% "Last: ended early by key hold"
            text = qsTr("Last: ended early by key hold")
            break
        case "charger":
            //% "Last: ended early when charging started"
            text = qsTr("Last: ended early when charging started")
            break
        case "entered":
            //% "Last: powered off at %1"
            text = qsTr("Last: powered off at %1")
            break
        default:
            //% "Last: ended"
            text = qsTr("Last: ended")
        }
        if (last.time !== "")
            text = text.arg(last.time)
        if (last.hook === "fail") {
            if (last.detail !== "")
                //% "The restart check failed: %1"
                text += " " + qsTr("The restart check failed: %1").arg(last.detail)
            else
                //% "The restart check failed."
                text += " " + qsTr("The restart check failed.")
        }
        return text
    }

    function estimateText(e) {
        switch (e.kind) {
        case "range":
            //: %1 and %2 are percentages like "0.1" and "0.3"
            //% "About %1-%2% battery per hour"
            return qsTr("About %1-%2% battery per hour").arg(e.lo).arg(e.hi)
        case "single":
            //% "About %1% battery per hour"
            return qsTr("About %1% battery per hour").arg(e.value)
        case "upto":
            //% "Up to %1% battery per hour"
            return qsTr("Up to %1% battery per hour").arg(e.hi)
        case "tiny":
            //% "Under 0.1% battery per hour"
            return qsTr("Under 0.1% battery per hour")
        }
        return ""
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function load() {
            var request = ++root.loadRequest
            typedCall("GetBandSchedule", [], function(result) {
                if (request !== root.loadRequest)
                    return
                root.info = PowerManagementUi.bandInfoFromJson(result)
                if (root.info === null)
                    console.log("BAND mode schedule: invalid reply")
                root.loaded = true
            }, function(error) {
                if (request !== root.loadRequest)
                    return
                // An older powerd has no GetBandSchedule at all.
                console.log("BAND mode schedule D-Bus error:", error)
                root.info = null
                root.loaded = true
            })
        }

        // Partial update. Whatever powerd answers, re-read the real state so
        // no row shows something powerd did not accept.
        function update(changes) {
            var payload = PowerManagementUi.bandUpdateJson(changes)
            if (payload === "")
                return
            var group = changes.heart_rate === undefined
                    && changes.tilt_to_wake === undefined
                ? "schedule" : "sensors"
            function refused(reason) {
                console.log("BAND mode change not saved:", reason)
                root.saveFault = group
                load()
            }
            root.saveFault = ""
            typedCall("SetBandSchedule",
                [{"type": "s", "value": payload}],
                function(accepted) {
                    if (accepted)
                        load()
                    else
                        refused("rejected by powerd")
                }, refused)
        }

        function bandScheduleChanged() {
            load()
        }

        Component.onCompleted: load()
    }

    Component { id: editLayer; BandScheduleEditPage {} }
    Component { id: startLayer; BandStartPage {} }

    AdaptiveLabel {
        objectName: "bandUnavailableLabel"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.loaded && !root.available
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        //% "Not available on this build"
        text: qsTr("Not available on this build")
        color: Theme.healthWarn
        font.pixelSize: UiScale.textPx(Dims.l(4.5))
        font.family: Theme.fontFamily
    }

    AdaptiveLabel {
        objectName: "bandStatusLabel"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.available && text !== ""
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: root.available ? root.statusText(root.status) : ""
        color: root.toneColor(root.status.tone)
        font.pixelSize: UiScale.textPx(Dims.l(4.5))
        font.family: Theme.fontFamily
    }

    AdaptiveLabel {
        objectName: "bandIntroLabel"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        //% "Time and steps stay on. Everything else sleeps. Alarms still wake the watch."
        text: qsTr("Time and steps stay on. Everything else sleeps. Alarms still wake the watch.")
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
    }

    AdaptiveLabeledSwitch {
        objectName: "bandScheduleSwitch"
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        enabled: root.available
        //% "On a schedule"
        text: qsTr("On a schedule")
        checked: root.available && root.info.enabled
        onToggled: {
            if (enabled && nextChecked !== (root.info && root.info.enabled))
                powerd.update({"enabled": nextChecked})
        }
    }

    AdaptiveActionButton {
        objectName: "bandBedtimeButton"
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        enabled: root.available && root.info.enabled
        //% "Starts %1"
        text: qsTr("Starts %1").arg(root.clockOrBlank(
            root.info ? root.info.bedtimeMinute : 0))
        icon: "ios-moon-outline"
        onClicked: layerStack.push(editLayer, {field: "bedtime"})
    }

    // Also editable with the schedule off: "Start BAND now" runs until it.
    AdaptiveActionButton {
        objectName: "bandWakeButton"
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        enabled: root.available
        //% "Ends %1"
        text: qsTr("Ends %1").arg(root.clockOrBlank(
            root.info ? root.info.wakeMinute : 0))
        icon: "ios-alarm-outline"
        onClicked: layerStack.push(editLayer, {field: "wake"})
    }

    AdaptiveLabel {
        objectName: "bandScheduleError"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.saveFault === "schedule"
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        //% "Couldn't save"
        text: qsTr("Couldn't save")
        color: Theme.healthBad
        font.pixelSize: UiScale.textPx(Dims.l(4.5))
        font.family: Theme.fontFamily
    }

    RowSeparator {}

    AdaptiveLabel {
        objectName: "bandSensorsHeading"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        //% "Sensors in BAND mode"
        text: qsTr("Sensors in BAND mode")
        color: Theme.textPrimary
        font.pixelSize: UiScale.textPx(Dims.l(5))
        font.family: Theme.fontFamily
        font.weight: Font.DemiBold
    }

    // The MCU can only keep steps, or steps and heart rate at the interval
    // fixed in its firmware, so these two rows are the BAND profiles.
    CompactListItem {
        objectName: "bandSensorsSteps"
        readonly property bool chosen: root.available && !root.heartRateOn
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        enabled: root.available
        opacity: enabled ? 1 : 0.5
        //% "Steps only"
        title: qsTr("Steps only")
        //% "Longest battery"
        subtitle: qsTr("Longest battery")
        iconName: chosen ? "ios-radio-button-on" : "ios-radio-button-off"
        highlight: chosen
        onClicked: root.chooseHeartRate(false)
    }

    CompactListItem {
        objectName: "bandSensorsHeartRate"
        readonly property bool chosen: root.heartRateOn
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        enabled: root.heartRateSupported
        opacity: enabled ? 1 : 0.5
        //% "Steps + heart rate"
        title: qsTr("Steps + heart rate")
        subtitle: root.available && !root.heartRateSupported
            //% "Not supported on this watch"
            ? qsTr("Not supported on this watch")
            //% "Heart rate every 2 minutes"
            : qsTr("Heart rate every 2 minutes")
        iconName: chosen ? "ios-radio-button-on" : "ios-radio-button-off"
        highlight: chosen
        onClicked: root.chooseHeartRate(true)
    }

    AdaptiveLabeledSwitch {
        objectName: "bandTiltSwitch"
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        visible: root.tiltToWakeSupported
        enabled: visible
        //% "Wake on tilt"
        text: qsTr("Wake on tilt")
        checked: root.tiltToWakeSupported && root.info.tiltToWake
        onToggled: {
            if (enabled && nextChecked !== root.info.tiltToWake)
                powerd.update({"tilt_to_wake": nextChecked})
        }
    }

    AdaptiveLabel {
        objectName: "bandTiltNote"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.tiltToWakeSupported
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: root.tiltToWakeSupported && root.info.tiltToWake
            //% "Raising your wrist lights the screen."
            ? qsTr("Raising your wrist lights the screen.")
            //% "Only a button press lights the screen."
            : qsTr("Only a button press lights the screen.")
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
    }

    AdaptiveLabel {
        objectName: "bandSensorsHint"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.heartRateSupported || root.tiltToWakeSupported
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        //% "Applies the next time BAND mode starts."
        text: qsTr("Applies the next time BAND mode starts.")
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
    }

    AdaptiveLabel {
        objectName: "bandSensorsError"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.saveFault === "sensors"
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: qsTr("Couldn't save")
        color: Theme.healthBad
        font.pixelSize: UiScale.textPx(Dims.l(4.5))
        font.family: Theme.fontFamily
    }

    RowSeparator {}

    AdaptiveActionButton {
        objectName: "bandStartButton"
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        enabled: root.available
        //% "Start BAND now"
        text: qsTr("Start BAND now")
        icon: "ios-power-outline"
        onClicked: layerStack.push(startLayer)
    }

    AdaptiveLabel {
        objectName: "bandLastLabel"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.available && text !== ""
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: root.available && root.lastNight
            ? root.lastText(root.lastNight) : ""
        color: root.lastNight ? root.toneColor(root.lastNight.tone)
                              : Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
        opacity: 0.85
    }

    AdaptiveLabel {
        objectName: "bandEstimateLabel"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.available && text !== ""
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: root.estimateText(root.estimate)
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
        opacity: 0.7
    }

    AdaptiveLabel {
        objectName: "bandCopyLabel"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        //% "Notifications and sync pause. Sleep is added when the watch wakes. After 7 hours the watch wakes for a moment, then carries on until the end time. It is not used while charging. To leave early, put it on the charger or hold the side key for 15 seconds."
        text: qsTr("Notifications and sync pause. Sleep is added when the watch wakes. After 7 hours the watch wakes for a moment, then carries on until the end time. It is not used while charging. To leave early, put it on the charger or hold the side key for 15 seconds.")
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
        opacity: 0.7
    }
}
