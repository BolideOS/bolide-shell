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

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.DBus 2.0
import "SyncSchedule.js" as SyncSchedule
import "PowerManagementUi.js" as PowerManagementUi

// Power off into low-power mode right away, until the next wake-up time.
// powerd turns the screen off first and enters once it reports off.
Item {
    id: root

    property var info: null
    property bool loaded: false
    property bool starting: false
    property string failure: ""
    property int nowEpoch: 0

    readonly property bool available: info !== null && info.available === true
    readonly property int seconds: info
        ? PowerManagementUi.startNowSeconds(info.wakeMinute, nowEpoch) : 0
    readonly property string veto: available
        ? PowerManagementUi.startNowVeto(info.vetoes) : ""
    readonly property bool canStart: available && !starting && veto === ""
        && info.state !== "entering"
    // Stays tappable while vetoed: powerd only tells us about a changed
    // schedule, not about a veto that went away, so a tap re-checks.
    readonly property bool canTap: !starting
        && !(available && info.state === "entering")

    // The page keeps no timer: it looks again when it comes back on screen,
    // when the charger changes and when the button is tapped.
    onVisibleChanged: {
        if (visible && loaded)
            powerd.load()
    }

    Connections {
        target: powerdDisplay
        function onChargerConnectedChanged() { powerd.load() }
    }

    function untilText() {
        var until = new Date((nowEpoch + seconds) * 1000)
        return SyncSchedule.clockText(until.getHours() * 60 + until.getMinutes())
    }

    function vetoText(reason) {
        switch (reason) {
        case "charger":
            //% "Take the watch off the charger first."
            return qsTr("Take the watch off the charger first.")
        case "lease":
            //% "A workout or other activity is still running."
            return qsTr("A workout or other activity is still running.")
        case "battery_low":
            //% "The battery is too low."
            return qsTr("The battery is too low.")
        case "alarm_soon":
            //% "An alarm is due too soon."
            return qsTr("An alarm is due too soon.")
        case "rtc_invalid":
            //% "The watch clock is not set."
            return qsTr("The watch clock is not set.")
        case "helper_missing":
        case "exit_hook_missing":
            //% "Low-power mode is not installed correctly."
            return qsTr("Low-power mode is not installed correctly.")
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
            typedCall("GetBandSchedule", [], function(result) {
                root.nowEpoch = Math.floor(Date.now() / 1000)
                root.info = PowerManagementUi.bandInfoFromJson(result)
                root.loaded = true
            }, function(error) {
                console.log("Start now D-Bus error:", error)
                root.info = null
                root.loaded = true
            })
        }

        function start() {
            root.nowEpoch = Math.floor(Date.now() / 1000)
            root.starting = true
            root.failure = ""
            typedCall("EnterBand",
                [{"type": "s", "value": "idle:" + root.seconds}],
                function(result) {
                    var reply = PowerManagementUi.bandEnterReply(result)
                    if (reply.ok) {
                        giveUp.restart()
                        return
                    }
                    root.starting = false
                    root.failure = root.vetoText(reply.veto) !== ""
                        ? root.vetoText(reply.veto)
                        //% "Could not start: %1"
                        : qsTr("Could not start: %1").arg(reply.detail)
                    load()
                }, function(error) {
                    root.starting = false
                    root.failure = qsTr("Could not start: %1").arg(error)
                })
        }

        function bandScheduleChanged() {
            load()
        }

        Component.onCompleted: load()
    }

    // powerd drops a pending entry after 10 s; if the watch is still running
    // well after that, it did not power off.
    Timer {
        id: giveUp
        interval: 15000
        onTriggered: {
            root.starting = false
            //% "The watch did not power off. Try again."
            root.failure = qsTr("The watch did not power off. Try again.")
            powerd.load()
        }
    }

    Flickable {
        anchors {
            top: title.bottom
            left: parent.left
            right: parent.right
            bottom: startButton.top
            leftMargin: Dims.w(8)
            rightMargin: Dims.w(8)
        }
        contentHeight: details.implicitHeight
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: details
            width: parent.width
            spacing: Dims.h(2)

            AdaptiveLabel {
                objectName: "bandStartDescription"
                width: parent.width
                visible: root.available
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                //% "Powers off now until %1. Only time and steps show. Hold the side key for 15 seconds or charge to wake. An earlier alarm wakes it sooner."
                text: qsTr("Powers off now until %1. Only time and steps show. Hold the side key for 15 seconds or charge to wake. An earlier alarm wakes it sooner.")
                    .arg(root.untilText())
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: Theme.fontFamily
            }

            AdaptiveLabel {
                objectName: "bandStartHeartRate"
                width: parent.width
                visible: root.available && root.info.heartRateSupported
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.available && root.info.heartRate
                    //% "Heart rate keeps recording."
                    ? qsTr("Heart rate keeps recording.")
                    //% "Heart rate pauses."
                    : qsTr("Heart rate pauses.")
                color: Theme.textSecondary
                font.pixelSize: UiScale.textPx(Dims.l(4))
                font.family: Theme.fontFamily
            }

            AdaptiveLabel {
                objectName: "bandStartStatus"
                width: parent.width
                visible: text !== ""
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: {
                    if (root.starting
                            || (root.available && root.info.state === "entering"))
                        return qsTr("Powering off now")
                    if (root.veto !== "")
                        return root.vetoText(root.veto)
                    if (root.loaded && !root.available)
                        return qsTr("Not available on this build")
                    return root.failure
                }
                color: root.starting ? Theme.textPrimary : Theme.healthWarn
                font.pixelSize: UiScale.textPx(Dims.l(4.5))
                font.family: Theme.fontFamily
            }
        }
    }

    AdaptiveActionButton {
        id: startButton
        objectName: "bandStartConfirmButton"
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: Dims.w(8)
            rightMargin: Dims.w(8)
            bottomMargin: Dims.h(5)
        }
        height: Math.max(UiScale.controlPx(64), Dims.h(20))
        enabled: root.canTap
        opacity: root.canStart || root.starting ? 1.0 : 0.6
        //% "Start"
        text: qsTr("Start")
        icon: "ios-power-outline"
        onClicked: {
            if (root.canStart)
                powerd.start()
            else
                powerd.load()
        }
    }

    PageTitle {
        id: title
        //% "Start now"
        text: qsTr("Start now")
    }
}
