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
import Nemo.DBus 2.0

// The Bluetooth heart rate strap powerd uses in workouts: which one, its state
// and, for a minute after check(), its reading. powerd turns Bluetooth on for
// it, so this works with Bluetooth switched off.
Item {
    id: root

    // GetHeartRateStrap's object; empty until loaded.
    property var info: ({})
    readonly property string address: info.address || ""
    readonly property string name: info.name || ""
    readonly property int bpm: info.bpm || 0
    // Choosing or forgetting a strap failed.
    property bool refused: false

    readonly property string statusText: {
        if (bpm > 0)
            //% "%1 bpm"
            return qsTr("%1 bpm").arg(bpm)
        if (info.last_check === "failed")
            //% "Not found. Put it on and tap to try again."
            return qsTr("Not found. Put it on and tap to try again.")
        if (info.last_check === "") {
            switch (info.state) {
            case "starting":
                //% "Starting Bluetooth…"
                return qsTr("Starting Bluetooth…")
            case "unavailable":
                //% "Bluetooth is not available"
                return qsTr("Bluetooth is not available")
            case "searching":
            case "connecting":
                //% "Looking for the strap. Put it on."
                return qsTr("Looking for the strap. Put it on.")
            case "connected":
                //% "Waiting for your pulse…"
                return qsTr("Waiting for your pulse…")
            }
        }
        //% "Used in workouts. Tap to check."
        return qsTr("Used in workouts. Tap to check.")
    }

    visible: false

    function choose(address, name) {
        powerd.set(address, name)
    }

    function forget() {
        powerd.set("", "")
    }

    function check() {
        powerd.typedCall("CheckHeartRateStrap", [])
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function load() {
            typedCall("GetHeartRateStrap", [], function(json) {
                try {
                    root.info = JSON.parse(json)
                } catch (error) {
                    root.info = {}
                }
            }, function(error) {
                console.log("Heart rate strap:", error)
            })
        }

        function set(address, name) {
            function done(accepted) { root.refused = !accepted }
            root.refused = false
            typedCall("SetHeartRateStrap",
                      [{"type": "s", "value": address},
                       {"type": "s", "value": name}],
                      done, function() { done(false) })
        }

        function heartRateStrapChanged() {
            load()
        }

        Component.onCompleted: load()
    }
}
