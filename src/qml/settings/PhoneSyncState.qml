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
 * What powerd says about the sync with the phone, and how often it runs.
 * It listens for changes as long as it exists.
 */

import QtQuick 2.9
import Nemo.DBus 2.0
import "SyncSchedule.js" as SyncSchedule

Item {
    id: root

    // GetPhoneSyncState's {active, paused, airplane, last_result, ...}. Null
    // with a powerd that cannot sync.
    property var phone: null
    property var schedule: ({interval_minutes: 0, start_minute: 0})

    readonly property int minutes: schedule.interval_minutes
    // Why there is no sync for now, such as "airplane"; or empty.
    readonly property string paused: phone === null || minutes === 0 ? ""
        : phone.airplane ? "airplane" : phone.paused || ""
    readonly property string choiceText: minutes > 0
        //: %1 is a time like "6 h"
        ? qsTr("Every %1").arg(SyncSchedule.intervalText(minutes, ""))
        : SyncSchedule.intervalText(minutes, qsTr("Off"), qsTr("Instant"))
    readonly property string summary: phone === null ? ""
        : pausedText(qsTr("Paused: airplane mode"),
                     qsTr("Paused: Bluetooth is off"),
                     qsTr("Paused: battery is low"),
                     qsTr("Paused: it did not work")) || choiceText

    readonly property var apps: phone !== null && phone.apps ? phone.apps : []
    // Empty while no app has synced.
    readonly property string appsText: apps.length === 0 ? ""
        : appText("SilentPulse", "link") + "\n"
            + appText("Microcore", "microcore")
    readonly property string missingApp: apps.length === 0 ? ""
        : apps.indexOf("link") < 0 ? "SilentPulse"
        : apps.indexOf("microcore") < 0 ? "Microcore" : ""

    visible: false

    // BAND has the watch to itself, so nobody sees that it pauses this.
    function pausedText(airplane, bluetoothOff, lowBattery, failed) {
        return {airplane: airplane, bluetooth_off: bluetoothOff,
                low_battery: lowBattery, failed: failed}[paused] || ""
    }

    function appText(name, app) {
        return (apps.indexOf(app) < 0
            //: %1 is an app's name
            ? qsTr("%1: not set up") : qsTr("%1: connected")).arg(name)
    }

    // Method is "SyncNow", "PairPhone" or "CancelPairPhone". done gets its
    // answer.
    function ask(method, done) {
        powerd.typedCall(method, [], done, function(error) {
            console.log("Phone sync D-Bus error:", error)
            done("failed")
        })
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function load(method, done) {
            typedCall(method, [], function(result) {
                try {
                    done(JSON.parse(result))
                } catch (error) {
                    console.log("Phone sync:", method, "invalid:", error)
                }
            }, function(error) {
                console.log("Phone sync D-Bus error:", error)
            })
        }

        function phoneSyncChanged() {
            load("GetPhoneSyncState", function(state) {
                root.phone = "active" in state ? state : null
            })
        }

        function radioSyncScheduleChanged() {
            load("GetRadioSyncSchedule", function(schedules) {
                if (schedules.bluetooth)
                    root.schedule = schedules.bluetooth
            })
        }

        Component.onCompleted: {
            phoneSyncChanged()
            radioSyncScheduleChanged()
        }
    }
}
