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
 * Power management — every scheduled / power-saving rule: screen timeout and
 * wake behaviour, Bluetooth/Wi-Fi radio schedules (both the "on for sync" and
 * the "off for bedtime" side), and the Power Saver bedtime schedule that
 * powers the whole watch off until a wake-up time (BandScheduleSection).
 *
 * Reached from the Battery hub and from deep links at the bottom of
 * Bluetooth/Wi-Fi/Display. highlightSection narrows the page to that
 * section's group (screen, radios or sleep) and blinks (Samsung-style) the
 * matching header; without it every group is shown.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import org.bolide.settings 1.0
import Nemo.DBus 2.0
import "SyncSchedule.js" as SyncSchedule
import "PowerManagementUi.js" as PowerManagementUi

Item {
    id: root
    objectName: "powerManagementPage"

    // One of "screen", "bluetooth", "wifi", "sync", "sleep". Set by the
    // Battery hub, the deep-link rows (PowerManagementLinkRow) and by the
    // "syncschedule" page-key alias in main.qml's openPage().
    property string highlightSection: ""
    readonly property string shownGroup:
        PowerManagementUi.sectionGroup(highlightSection)

    function shows(group) {
        return shownGroup === "" || shownGroup === group
    }

    readonly property real rowHeight: Math.max(Dims.h(18), UiScale.controlPx(44))
    // Always-on, tilt and tap wake can't be configured on every backend.
    readonly property bool inputPolicyEditable:
        powerdDisplay.serviceAvailable
        && powerdDisplay.stateKnown
        && powerdDisplay.inputPolicySupported

    // ─── Screen timeout state ──────────────────────────────────────────
    property var timeoutChoicesMs: [5000, 7000, 15000, 30000, 60000, 120000, 300000]
    property int timeoutMs: 7000
    property bool timeoutLoaded: false

    function timeoutLabel(ms) {
        return PowerManagementUi.timeoutLabel(ms)
    }
    readonly property var timeoutLabels: PowerManagementUi.timeoutLabels(timeoutChoicesMs)

    // ─── Scheduled sync ("on") state ───────────────────────────────────
    property var syncSchedules: ({})

    function syncRowTitle(radio) {
        var entry = syncSchedules[radio]
        var minutes = entry ? entry.interval_minutes : 0
        //% "Off"
        var offText = qsTr("Off")
        var name = radio === "bluetooth"
            //% "Bluetooth"
            ? qsTr("Bluetooth")
            //% "Wi-Fi"
            : qsTr("Wi-Fi")
        return name + ": " + SyncSchedule.intervalText(minutes, offText)
    }

    // ─── Radio "off" schedule state ────────────────────────────────────
    property var offSchedules: ({})

    function offRowTitle(radio) {
        var entry = offSchedules[radio]
        var minutes = entry ? entry.interval_minutes : 0
        //% "Always on"
        var alwaysOnText = qsTr("Always on")
        var name = radio === "bluetooth"
            ? qsTr("Bluetooth")
            : qsTr("Wi-Fi")
        if (minutes <= 0)
            return name + ": " + alwaysOnText
        //: %1 is a time like "23:00", %2 an interval like "24 h"
        //% "%1: off at %2, every %3"
        return qsTr("%1: off at %2, every %3").arg(name)
            .arg(SyncSchedule.clockText(entry.start_minute))
            .arg(SyncSchedule.intervalText(minutes, alwaysOnText))
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function handleError(error) {
            console.log("Power management D-Bus error:", error)
        }

        function loadTimeout() {
            typedCall("GetDisplayTimeoutChoicesMs", [], function(result) {
                var choices = PowerManagementUi.timeoutChoicesFromJson(result)
                if (choices)
                    root.timeoutChoicesMs = choices
                else
                    console.log("Timeout choices invalid:", result)
            }, handleError)
            loadTimeoutValue()
        }

        function loadTimeoutValue() {
            typedCall("GetDisplayTimeoutMs", [], function(ms) {
                root.timeoutMs = ms
                root.timeoutLoaded = true
            }, handleError)
        }

        // The page shows the chosen value right away; when powerd refuses
        // it or the call fails, read back what powerd really applies.
        function setTimeoutMs(ms) {
            typedCall("SetDisplayTimeoutMs",
                [{"type": "i", "value": ms}],
                function(accepted) {
                    if (!accepted) {
                        console.log("Display timeout rejected by powerd")
                        loadTimeoutValue()
                    }
                }, function(error) {
                    handleError(error)
                    loadTimeoutValue()
                })
        }

        function displayTimeoutChanged(ms) {
            root.timeoutMs = ms
        }

        function loadSyncSchedule() {
            typedCall("GetRadioSyncSchedule", [], function(result) {
                try {
                    root.syncSchedules = JSON.parse(result)
                } catch (error) {
                    console.log("Sync schedule invalid:", error)
                }
            }, handleError)
        }

        function radioSyncScheduleChanged() {
            loadSyncSchedule()
        }

        function loadOffSchedule() {
            typedCall("GetRadioOffSchedule", [], function(result) {
                try {
                    root.offSchedules = JSON.parse(result)
                } catch (error) {
                    console.log("Radio off schedule invalid:", error)
                }
            }, handleError)
        }

        function radioOffScheduleChanged() {
            loadOffSchedule()
        }

        Component.onCompleted: {
            loadTimeout()
            loadSyncSchedule()
            loadOffSchedule()
        }
    }

    Component { id: syncEditLayer; SyncScheduleEditPage {} }
    Component { id: offEditLayer; RadioOffScheduleEditPage {} }

    // ─── Scroll-to-section + Samsung-style title blink ─────────────────
    // Three short highlight pulses (~1.2s total), then it stops for good:
    // no looping/idle animation afterwards.
    SequentialAnimation {
        id: blinkAnim
        property var blinkTarget: null
        loops: 3
        running: false
        ColorAnimation {
            target: blinkAnim.blinkTarget
            property: "color"
            to: Theme.textAccent
            duration: 200
        }
        ColorAnimation {
            target: blinkAnim.blinkTarget
            property: "color"
            to: Theme.textPrimary
            duration: 200
        }
        onRunningChanged: {
            if (!running && blinkAnim.blinkTarget)
                blinkAnim.blinkTarget.color = Theme.textPrimary
        }
    }

    function blink(item) {
        if (!item)
            return
        blinkAnim.stop()
        blinkAnim.blinkTarget = item
        blinkAnim.start()
    }

    function headerFor(key) {
        switch (key) {
        case "screen": return screenHeader
        case "bluetooth": return bluetoothHeader
        case "wifi": return wifiHeader
        case "sync": return syncHeader
        case "sleep": return sleepHeader
        }
        return null
    }

    function scrollToSection(key) {
        var header = headerFor(key)
        if (!header)
            return
        var targetY = Math.max(0, Math.min(
            header.mapToItem(contentColumn, 0, 0).y,
            Math.max(0, flick.contentHeight - flick.height)))
        flick.contentY = targetY
        blink(header)
    }

    Component.onCompleted: {
        if (root.highlightSection !== "")
            Qt.callLater(function() {
                root.scrollToSection(root.highlightSection)
            })
    }

    onHighlightSectionChanged: {
        if (root.highlightSection !== "")
            Qt.callLater(function() {
                root.scrollToSection(root.highlightSection)
            })
    }

    Flickable {
        id: flick
        objectName: "powerManagementFlickable"
        anchors {
            left: parent.left
            right: parent.right
            top: pageTitle.bottom
            bottom: parent.bottom
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: Dims.h(3)
        }
        contentHeight: contentColumn.implicitHeight
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Behavior on contentY {
            NumberAnimation { duration: 220; easing.type: Easing.OutQuad }
        }

        Column {
            id: contentColumn
            width: parent.width
            spacing: Dims.h(1)
            bottomPadding: DeviceSpecs.hasRoundScreen ? Dims.h(14) : Dims.h(8)

            // ───── Screen ─────
            Column {
                objectName: "screenSectionGroup"
                width: parent.width
                spacing: Dims.h(1)
                visible: root.shows("screen")

                AdaptiveLabel {
                    id: screenHeader
                    objectName: "screenSectionHeader"
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    // The page title already names a single group.
                    visible: root.shownGroup === ""
                    text: qsTr("Screen")
                    color: Theme.textPrimary
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                AdaptiveOptionCycler {
                    objectName: "screenTimeoutOption"
                    width: parent.width
                    height: Math.max(rowHeight, implicitHeight)
                    text: qsTr("Screen timeout")
                    valueArray: root.timeoutChoicesMs
                    displayArray: root.timeoutLabels
                    currentValue: root.timeoutMs
                    onValueChanged: {
                        root.timeoutMs = value
                        powerd.setTimeoutMs(value)
                    }
                }

                RowSeparator {}

                AdaptiveLabeledSwitch {
                    objectName: "wakeOnTiltSwitch"
                    height: Math.max(rowHeight, implicitHeight)
                    width: parent.width
                    enabled: root.inputPolicyEditable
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
                    objectName: "wakeOnTiltNote"
                    width: parent.width * 0.88
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: powerdDisplay.stateKnown
                            && !powerdDisplay.inputPolicySupported
                        //% "Not supported on this watch"
                        ? qsTr("Not supported on this watch")
                        //% "Turn this off to wake only by pressing the button."
                        : qsTr("Turn this off to wake only by pressing the button.")
                    color: Theme.textSecondary
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: Theme.fontFamily
                    opacity: 0.7
                }

                RowSeparator {}

                AdaptiveLabeledSwitch {
                    objectName: "alwaysOnDisplaySwitch"
                    height: Math.max(rowHeight, implicitHeight)
                    width: parent.width
                    enabled: root.inputPolicyEditable
                    //% "Always-on display"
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
                        ? qsTr("Display policy unavailable: %1").arg(
                            powerdDisplay.fault || powerdDisplay.stateStatus)
                        : (powerdDisplay.inputPolicySupported
                            ? qsTr("Applied by bolide-powerd")
                            : qsTr("Not supported on this watch"))
                    color: powerdDisplay.stateKnown
                        ? Theme.textSecondary : Theme.healthBad
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: Theme.fontFamily
                    opacity: 0.7
                }

                RowSeparator {}
                Item { width: 1; height: Dims.h(2) }
            }

            Column {
                objectName: "radiosSectionGroup"
                width: parent.width
                spacing: Dims.h(1)
                visible: root.shows("radios")

                // ───── Bluetooth radio schedule ─────
                AdaptiveLabel {
                    id: bluetoothHeader
                    objectName: "bluetoothSectionHeader"
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: qsTr("Bluetooth radio schedule")
                    color: Theme.textPrimary
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                AdaptiveActionButton {
                    objectName: "bluetoothOffScheduleButton"
                    width: parent.width
                    height: Math.max(rowHeight, implicitHeight)
                    text: root.offRowTitle("bluetooth")
                    icon: "ios-bluetooth-outline"
                    onClicked: layerStack.push(offEditLayer, {radio: "bluetooth"})
                }

                AdaptiveLabel {
                    width: parent.width * 0.9
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    //% "Nudges Bluetooth off at bedtime. You, a profile, or the scheduled sync below can still turn it back on."
                    text: qsTr("Nudges Bluetooth off at bedtime. You, a profile, or the scheduled sync below can still turn it back on.")
                    color: Theme.textSecondary
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: Theme.fontFamily
                    opacity: 0.7
                }

                RowSeparator {}
                Item { width: 1; height: Dims.h(2) }

                // ───── Wi-Fi radio schedule ─────
                AdaptiveLabel {
                    id: wifiHeader
                    objectName: "wifiSectionHeader"
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: DeviceSpecs.hasWlan
                    text: qsTr("Wi-Fi radio schedule")
                    color: Theme.textPrimary
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                AdaptiveActionButton {
                    objectName: "wifiOffScheduleButton"
                    width: parent.width
                    visible: DeviceSpecs.hasWlan
                    height: Math.max(rowHeight, implicitHeight)
                    text: root.offRowTitle("wifi")
                    icon: "ios-wifi-outline"
                    onClicked: layerStack.push(offEditLayer, {radio: "wifi"})
                }

                RowSeparator { visible: DeviceSpecs.hasWlan }
                Item { width: 1; height: Dims.h(2); visible: DeviceSpecs.hasWlan }

                // ───── Scheduled sync ─────
                AdaptiveLabel {
                    id: syncHeader
                    objectName: "syncSectionHeader"
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: qsTr("Scheduled sync")
                    color: Theme.textPrimary
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                AdaptiveLabel {
                    width: parent.width * 0.9
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    //% "The radio turns on at the chosen time, then again at every interval, and switches itself off once idle."
                    text: qsTr("The radio turns on at the chosen time, then again at every interval, and switches itself off once idle.")
                    color: Theme.textSecondary
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: Theme.fontFamily
                    opacity: 0.7
                }

                AdaptiveActionButton {
                    objectName: "bluetoothSyncScheduleButton"
                    width: parent.width
                    height: Math.max(rowHeight, implicitHeight)
                    text: root.syncRowTitle("bluetooth")
                    icon: "ios-bluetooth-outline"
                    onClicked: layerStack.push(syncEditLayer, {radio: "bluetooth"})
                }

                AdaptiveActionButton {
                    objectName: "wifiSyncScheduleButton"
                    width: parent.width
                    visible: DeviceSpecs.hasWlan
                    height: Math.max(rowHeight, implicitHeight)
                    text: root.syncRowTitle("wifi")
                    icon: "ios-wifi-outline"
                    onClicked: layerStack.push(syncEditLayer, {radio: "wifi"})
                }

                RowSeparator {}
                Item { width: 1; height: Dims.h(2) }
            }

            // ───── Sleep / low-power schedule ─────
            Column {
                objectName: "sleepSectionGroup"
                width: parent.width
                spacing: Dims.h(1)
                visible: root.shows("sleep")

                AdaptiveLabel {
                    id: sleepHeader
                    objectName: "sleepSectionHeader"
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: root.shownGroup === ""
                    text: qsTr("Sleep / low-power schedule")
                    color: Theme.textPrimary
                    font.pixelSize: UiScale.textPx(Dims.l(6))
                    font.family: Theme.fontFamily
                    font.weight: Font.DemiBold
                }

                AdaptiveLabel {
                    width: parent.width * 0.9
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.shownGroup === ""
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    //% "The Bluetooth/Wi-Fi off schedules above only switch the radios off at bedtime. Power Saver goes further and powers the whole watch off until your wake-up time."
                    text: qsTr("The Bluetooth/Wi-Fi off schedules above only switch the radios off at bedtime. Power Saver goes further and powers the whole watch off until your wake-up time.")
                    color: Theme.textSecondary
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    font.family: Theme.fontFamily
                    opacity: 0.7
                }

                BandScheduleSection {
                    width: parent.width
                }
            }
        }
    }

    PageTitle {
        id: pageTitle
        objectName: "powerManagementPageTitle"
        text: {
            switch (root.shownGroup) {
            case "screen":
                return qsTr("Screen")
            case "radios":
                //% "Radios & sync"
                return qsTr("Radios & sync")
            case "sleep":
                //% "Low-power mode"
                return qsTr("Low-power mode")
            }
            return qsTr("Power management")
        }
    }
}
