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
 * "Sync now", or "Pair a phone" while there is none, how the last sync went, how
 * often there is one and which of the phone's apps are set up. Hidden with a powerd that cannot do it.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import "SyncSchedule.js" as SyncSchedule

Column {
    id: root
    objectName: "phoneSyncSection"
    spacing: Dims.h(1)
    visible: phoneState !== null

    readonly property alias phoneState: sync.phone
    // What SyncNow said when it did not start.
    property string refusal: ""
    readonly property bool paired: phoneState !== null
        && phoneState.phone_known === true
    readonly property bool active: phoneState !== null && phoneState.active

    function statusText() {
        if (phoneState === null)
            return ""
        if (phoneState.pairing)
            return qsTr("Waiting for a phone to pair.")
        if (active)
            return phoneState.starting ? qsTr("Turning Bluetooth on.")
                : qsTr("Syncing. Keep your phone close.")
        if (refusal === "airplane")
            return qsTr("Airplane mode is on.")
        if (refusal !== "")
            return qsTr("Bluetooth did not turn on.")
        var paused = sync.pausedText(
            qsTr("Syncing is paused because airplane mode is on."),
            qsTr("Syncing is paused. Turn Bluetooth on to go on."),
            qsTr("Syncing is paused until the watch is charged."),
            qsTr("Syncing did not work. Tap Sync now to try again."))
        if (paused !== "")
            return paused
        if (!paired)
            return qsTr("No phone is paired yet.")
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
        return qsTr("Turns Bluetooth on for a few minutes, so your phone can sync.")
    }

    PhoneSyncState { id: sync }

    Component { id: editLayer; SyncScheduleEditPage {} }
    Component { id: pairLayer; PhonePairPage {} }

    AdaptiveActionButton {
        objectName: "phoneSyncButton"
        width: parent.width
        height: Math.max(UiScale.controlPx(Dims.h(19)), implicitHeight)
        enabled: !root.paired || !root.active
        text: root.paired ? qsTr("Sync now") : qsTr("Pair a phone")
        icon: root.paired ? "ios-sync" : "ios-bluetooth-outline"
        onClicked: {
            if (!root.paired) {
                layerStack.push(pairLayer)
                return
            }
            root.refusal = ""
            sync.ask("SyncNow", function(result) {
                if (result === "airplane" || result === "failed")
                    root.refusal = result
            })
        }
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

    RowSeparator {}

    CompactListItem {
        objectName: "phoneSyncHowOften"
        width: parent.width
        height: Math.max(UiScale.controlPx(64), implicitHeight)
        iconName: "ios-timer-outline"
        title: qsTr("How often")
        subtitle: sync.minutes > 0
            //: %1 is like "Every 6 h", %2 a time like "08:00"
            ? qsTr("%1, from %2").arg(sync.choiceText)
                .arg(SyncSchedule.clockText(sync.schedule.start_minute))
            : sync.choiceText
        onClicked: layerStack.push(editLayer, {radio: "bluetooth"})
    }

    AdaptiveLabel {
        objectName: "phoneSyncInstantNote"
        visible: sync.minutes < 0
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: qsTr("Instant keeps your phone connected and uses more battery.")
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: Theme.fontFamily
        opacity: 0.7
    }

    RowSeparator { visible: root.paired }

    AdaptiveLabel {
        objectName: "phoneSyncApps"
        visible: root.paired && text !== ""
        width: parent.width * 0.9
        anchors.horizontalCenter: parent.horizontalCenter
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: sync.appsText
        color: Theme.textSecondary
        font.pixelSize: UiScale.textPx(Dims.l(4.5))
        font.family: Theme.fontFamily
    }

    AdaptiveActionButton {
        objectName: "phonePairAnother"
        visible: root.paired
        width: parent.width
        height: Math.max(UiScale.controlPx(Dims.h(19)), implicitHeight)
        text: qsTr("Pair another phone")
        icon: "ios-bluetooth-outline"
        onClicked: layerStack.push(pairLayer)
    }
}
