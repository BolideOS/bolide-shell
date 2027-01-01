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
 * "Sync now": powerd turns Bluetooth on, lets the phone sync and turns it off
 * again. The same window is where a phone is paired. Hidden with a powerd
 * that cannot do it.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.DBus 2.0

Column {
    id: root
    objectName: "phoneSyncSection"
    spacing: Dims.h(1)
    visible: phoneState !== null

    // GetPhoneSyncState's {active, last_result, last_synced_ms, ...}.
    property var phoneState: null
    // What SyncNow said when it did not start.
    property string refusal: ""
    readonly property bool active: phoneState !== null && phoneState.active

    function statusText() {
        if (phoneState === null)
            return ""
        if (active)
            return qsTr("Syncing. Keep your phone close.")
        if (refusal === "airplane")
            return qsTr("Airplane mode is on.")
        if (refusal !== "")
            return qsTr("Bluetooth did not turn on.")
        switch (phoneState.last_result) {
        case "synced":
            //: %1 is a date and time
            return qsTr("Last sync: %1").arg(Qt.formatDateTime(
                new Date(phoneState.last_synced_ms), "d MMM hh:mm"))
        case "no_phone":
            return qsTr("No phone connected.")
        case "incomplete":
            return qsTr("The last sync did not finish.")
        case "failed":
            return qsTr("The last sync failed.")
        }
        return qsTr("Turns Bluetooth on for a few minutes, so your phone can sync or pair.")
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function load() {
            typedCall("GetPhoneSyncState", [], function(result) {
                try {
                    var state = JSON.parse(result)
                    root.phoneState = "active" in state ? state : null
                } catch (error) {
                    console.log("Phone sync state invalid:", error)
                }
            }, function(error) {
                console.log("Phone sync D-Bus error:", error)
            })
        }

        function phoneSyncChanged() {
            load()
        }

        function syncNow() {
            root.refusal = ""
            typedCall("SyncNow", [], function(result) {
                if (result === "airplane" || result === "failed")
                    root.refusal = result
            }, function(error) {
                console.log("Phone sync D-Bus error:", error)
                root.refusal = "failed"
            })
        }

        Component.onCompleted: load()
    }

    AdaptiveActionButton {
        objectName: "phoneSyncButton"
        width: parent.width
        height: Math.max(UiScale.controlPx(Dims.h(19)), implicitHeight)
        enabled: !root.active
        text: qsTr("Sync now")
        icon: "ios-sync"
        onClicked: powerd.syncNow()
    }

    AdaptiveLabel {
        objectName: "phoneSyncStatus"
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: root.statusText()
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
        opacity: 0.7
    }
}
