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
 * Power Saver at bedtime: the controls and status of powerd's BAND schedule
 * (the watch powers off at bedtime and an RTC timer wakes it at the wake-up
 * time). Lives in the Sleep / low-power section of the Power management page
 * and owns its own D-Bus connection, like the schedule edit pages do.
 *
 * Everything is driven by powerd's GetBandSchedule reply. If powerd lacks the
 * method (an older build), the reply is garbled, or powerd reports the
 * feature unavailable, the switch and both time buttons stay disabled and the
 * section says "Not available on this build" instead of offering a dead
 * control.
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
    spacing: Dims.h(1)

    readonly property real rowHeight: Math.max(Dims.h(18), UiScale.controlPx(44))

    // Normalised GetBandSchedule reply (PowerManagementUi.bandInfoFromJson),
    // or null while loading and whenever powerd cannot answer.
    property var info: null
    property bool loaded: false

    readonly property bool available: info !== null && info.available === true
    readonly property var status: PowerManagementUi.bandStatus(
        info, Math.floor(Date.now() / 1000))
    readonly property var lastNight: PowerManagementUi.bandLast(info)
    readonly property var estimate: info
        ? PowerManagementUi.bandEstimate(info.estimateMin, info.estimateMax)
        : ({"kind": "none"})

    function clockOrBlank(minute) {
        return info ? SyncSchedule.clockText(minute) : "--:--"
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
                //% "Next: powers off at %1 (tonight), wakes by %2"
                return qsTr("Next: powers off at %1 (tonight), wakes by %2")
                    .arg(s.bedtime).arg(s.wake)
            case "today":
                //% "Next: powers off at %1 (today), wakes by %2"
                return qsTr("Next: powers off at %1 (today), wakes by %2")
                    .arg(s.bedtime).arg(s.wake)
            case "tomorrow":
                //% "Next: powers off at %1 (tomorrow), wakes by %2"
                return qsTr("Next: powers off at %1 (tomorrow), wakes by %2")
                    .arg(s.bedtime).arg(s.wake)
            }
            //% "Next: powers off at %1, wakes by %2"
            return qsTr("Next: powers off at %1, wakes by %2")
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
                //% "Power Saver failed: %1"
                return qsTr("Power Saver failed: %1").arg(s.detail)
            //% "Power Saver failed to start"
            return qsTr("Power Saver failed to start")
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
            //% "Skipped: bedtime and wake-up are too close together"
            return qsTr("Skipped: bedtime and wake-up are too close together")
        case "suppressed":
            //% "Skipped until the next bedtime"
            return qsTr("Skipped until the next bedtime")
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

        function handleError(error) {
            console.log("Power Saver schedule D-Bus error:", error)
        }

        function load() {
            typedCall("GetBandSchedule", [], function(result) {
                root.info = PowerManagementUi.bandInfoFromJson(result)
                if (root.info === null)
                    console.log("Power Saver schedule: invalid reply")
                root.loaded = true
            }, function(error) {
                // An older powerd has no GetBandSchedule at all.
                handleError(error)
                root.info = null
                root.loaded = true
            })
        }

        // Partial update. Whatever powerd answers, re-read the real state so
        // the switch never shows something powerd did not accept.
        function update(changes) {
            var payload = PowerManagementUi.bandUpdateJson(changes)
            if (payload === "")
                return
            typedCall("SetBandSchedule",
                [{"type": "s", "value": payload}],
                function(accepted) {
                    if (!accepted)
                        console.log("Power Saver schedule rejected by powerd")
                    load()
                }, function(error) {
                    handleError(error)
                    load()
                })
        }

        function bandScheduleChanged() {
            load()
        }

        Component.onCompleted: load()
    }

    Component { id: editLayer; BandScheduleEditPage {} }
    Component { id: startLayer; BandStartPage {} }

    AdaptiveActionButton {
        objectName: "bandStartButton"
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        enabled: root.available
        //% "Start now"
        text: qsTr("Start now")
        icon: "ios-power-outline"
        onClicked: layerStack.push(startLayer)
    }

    AdaptiveLabeledSwitch {
        objectName: "bandScheduleSwitch"
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        enabled: root.available
        //% "Power Saver at bedtime"
        text: qsTr("Power Saver at bedtime")
        checked: root.available && root.info.enabled
        onToggled: {
            if (enabled && nextChecked !== (root.info && root.info.enabled))
                powerd.update({"enabled": nextChecked})
        }
    }

    // Offered only where powerd says the MCU can record heart rate while the
    // application processor is off. Its sampling interval is fixed in the
    // MCU firmware, so the only choice is whether to record it at all.
    AdaptiveOptionCycler {
        objectName: "bandSensorsCycler"
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        visible: root.available && root.info.heartRateSupported
        enabled: root.available && root.info.heartRateSupported
        //% "Sensors while off"
        text: qsTr("Sensors while off")
        valueArray: [false, true]
        displayArray: [
            //% "Steps only"
            qsTr("Steps only"),
            //% "Steps + heart rate"
            qsTr("Steps + heart rate")
        ]
        currentValue: root.available && root.info.heartRate
        onValueChanged: {
            if (enabled && value !== (root.info && root.info.heartRate))
                powerd.update({"heart_rate": value})
        }
    }

    AdaptiveLabel {
        objectName: "bandSensorsHint"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.available && root.info.heartRateSupported
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        //% "Heart rate is measured every 2 minutes while off and costs more battery. Applies from the next power off."
        text: qsTr("Heart rate is measured every 2 minutes while off and costs more battery. Applies from the next power off.")
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
        opacity: 0.7
    }

    AdaptiveActionButton {
        objectName: "bandBedtimeButton"
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        enabled: root.available
        //% "Bedtime %1"
        text: qsTr("Bedtime %1").arg(root.clockOrBlank(
            root.info ? root.info.bedtimeMinute : 0))
        icon: "ios-moon-outline"
        onClicked: layerStack.push(editLayer, {field: "bedtime"})
    }

    AdaptiveActionButton {
        objectName: "bandWakeButton"
        width: parent.width
        height: Math.max(root.rowHeight, implicitHeight)
        enabled: root.available
        //% "Wake-up %1"
        text: qsTr("Wake-up %1").arg(root.clockOrBlank(
            root.info ? root.info.wakeMinute : 0))
        icon: "ios-alarm-outline"
        onClicked: layerStack.push(editLayer, {field: "wake"})
    }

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
        objectName: "bandCopyLabel"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: root.available && root.info.heartRateSupported
                && root.info.heartRate
            //% "Powers the watch off at bedtime and wakes it by timer at your wake-up time, or after 7 hours if that is sooner. While it is off the watch shows only time and steps on its own display; heart rate keeps recording; notifications, sync and sleep logging pause. Not used while charging. An alarm before your wake-up time still wakes it early. Hold the side key for 15 seconds or place it on the charger to restart early."
            ? qsTr("Powers the watch off at bedtime and wakes it by timer at your wake-up time, or after 7 hours if that is sooner. While it is off the watch shows only time and steps on its own display; heart rate keeps recording; notifications, sync and sleep logging pause. Not used while charging. An alarm before your wake-up time still wakes it early. Hold the side key for 15 seconds or place it on the charger to restart early.")
            //% "Powers the watch off at bedtime and wakes it by timer at your wake-up time, or after 7 hours if that is sooner. While it is off the watch shows only time and steps on its own display; notifications, sync, heart rate and sleep logging pause. Not used while charging. An alarm before your wake-up time still wakes it early. Hold the side key for 15 seconds or place it on the charger to restart early."
            : qsTr("Powers the watch off at bedtime and wakes it by timer at your wake-up time, or after 7 hours if that is sooner. While it is off the watch shows only time and steps on its own display; notifications, sync, heart rate and sleep logging pause. Not used while charging. An alarm before your wake-up time still wakes it early. Hold the side key for 15 seconds or place it on the charger to restart early.")
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
        opacity: 0.7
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
}
