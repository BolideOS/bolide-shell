/*
 * Copyright (C) 2016 - Sylvia van Os <iamsylvie@openmailbox.org>
 * Copyright (C) 2015 - Florent Revest <revestflo@gmail.com>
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

/*
 * The radio is switched through powerd (RadioControl) because Bluetooth is
 * demand-gated and BlueZ only exists while it is requested. The device list
 * is BluetoothModel, which asks BlueZ asynchronously and scans only while this
 * page is showing.
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import org.bolide.settings 1.0

Item {
    id: root

    readonly property real sideMargin: Dims.w(12)
    readonly property int rowHeight: UiScale.controlPx(60)

    RadioControl {
        id: radio
        radio: "bluetooth"
    }

    BluetoothModel {
        id: bt
        scanning: root.visible && radio.requested
        onHeartRateStrapChosen: strap.choose(address, name)
    }

    HeartRateStrap { id: strap }

    readonly property string errorText: {
        switch (bt.lastError) {
        case "pair-failed":
            //% "Could not pair"
            return qsTr("Could not pair")
        case "connect-failed":
            //% "Could not connect"
            return qsTr("Could not connect")
        case "disconnect-failed":
            //% "Could not disconnect"
            return qsTr("Could not disconnect")
        }
        return ""
    }

    readonly property string statusText: {
        if (!radio.requested) {
            //% "Bluetooth is off"
            return radio.lastError !== "" ? radio.lastError : qsTr("Bluetooth is off")
        }
        if (radio.starting || !bt.powered) {
            //% "Starting Bluetooth…"
            return qsTr("Starting Bluetooth…")
        }
        if (root.errorText !== "") {
            return root.errorText
        }
        if (strap.refused) {
            //% "Could not save the strap"
            return qsTr("Could not save the strap")
        }
        if (bt.discovering) {
            //% "Scanning…"
            return qsTr("Scanning…")
        }
        if (bt.connected) {
            //% "Connected"
            return qsTr("Connected")
        }
        //% "Bluetooth is on"
        return qsTr("Bluetooth is on")
    }

    ListView {
        id: list
        anchors.fill: parent
        model: bt
        clip: true
        boundsBehavior: Flickable.DragOverBounds
        flickableDirection: Flickable.VerticalFlick

        header: Column {
            width: list.width

            Item { width: 1; height: UiScale.controlPx(60) }

            AdaptiveLabeledSwitch {
                width: parent.width
                height: Math.max(implicitHeight, UiScale.controlPx(60))
                horizontalPadding: root.sideMargin
                //% "Bluetooth"
                text: qsTr("Bluetooth")
                checked: radio.requested
                onToggled: radio.setRequested(nextChecked)
            }

            AdaptiveLabel {
                x: root.sideMargin
                width: parent.width - 2 * root.sideMargin
                color: Theme.textSecondary
                font.pixelSize: UiScale.textPx(Dims.l(4))
                wrapMode: Text.WordWrap
                text: root.statusText
            }

            CompactListItem {
                objectName: "heartRateStrapRow"
                visible: strap.address !== ""
                height: Math.max(implicitHeight, UiScale.controlPx(64))
                iconName: strap.bpm > 0 ? "ios-heart" : "ios-heart-outline"
                //% "Heart rate strap"
                title: strap.name || qsTr("Heart rate strap")
                subtitle: strap.statusText
                onClicked: strap.check()
            }

            Item { width: 1; height: Dims.h(2) }
        }

        delegate: Item {
            id: row
            width: list.width
            // The strap in use has its own row above.
            visible: model.address !== strap.address
            height: visible ? root.rowHeight : 0

            readonly property string deviceState: model.status
            readonly property string subtitle: {
                if (model.heartRateStrap) {
                    //% "Heart rate strap. Tap to use."
                    return qsTr("Heart rate strap. Tap to use.")
                }
                switch (row.deviceState) {
                case "connected":
                    //% "Connected"
                    return qsTr("Connected")
                case "connecting":
                    //% "Connecting…"
                    return qsTr("Connecting…")
                case "pairing":
                    //% "Pairing…"
                    return qsTr("Pairing…")
                case "disconnecting":
                    //% "Disconnecting…"
                    return qsTr("Disconnecting…")
                case "paired":
                    //% "Paired"
                    return qsTr("Paired")
                }
                //% "Tap to pair"
                return qsTr("Tap to pair")
            }

            Rectangle {
                anchors.fill: parent
                color: area.pressed ? Theme.menuHighlightColor : "transparent"
            }

            Icon {
                id: deviceIcon
                anchors {
                    left: parent.left
                    leftMargin: root.sideMargin
                    verticalCenter: parent.verticalCenter
                }
                width: UiScale.controlPx(30)
                height: width
                name: model.heartRateStrap ? "ios-heart-outline"
                    : model.connected ? "ios-bluetooth-connected"
                    : "ios-bluetooth"
                color: model.connected ? Theme.iconActive : Theme.iconInactive
            }

            Column {
                anchors {
                    left: deviceIcon.right
                    leftMargin: Dims.w(3)
                    right: parent.right
                    rightMargin: root.sideMargin
                    verticalCenter: parent.verticalCenter
                }

                AdaptiveLabel {
                    width: parent.width
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: Theme.textPrimary
                    font.pixelSize: UiScale.textPx(Dims.l(5))
                    text: model.name
                }
                AdaptiveLabel {
                    width: parent.width
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: Theme.textSecondary
                    font.pixelSize: UiScale.textPx(Dims.l(4))
                    text: row.subtitle
                }
            }

            MouseArea {
                id: area
                anchors.fill: parent
                onClicked: bt.activate(index)
            }
        }

        footer: Column {
            width: list.width

            AdaptiveLabel {
                visible: bt.powered && list.count === 0 && !bt.discovering
                x: root.sideMargin
                width: parent.width - 2 * root.sideMargin
                horizontalAlignment: Text.AlignHCenter
                color: Theme.textSecondary
                font.pixelSize: UiScale.textPx(Dims.l(4))
                //% "No devices found"
                text: qsTr("No devices found")
            }

            AdaptiveActionButton {
                visible: bt.powered
                width: parent.width
                height: Math.max(implicitHeight, UiScale.controlPx(56))
                //% "Scan again"
                text: qsTr("Scan again")
                icon: "ios-refresh"
                onClicked: bt.rescan()
            }

            AdaptiveActionButton {
                objectName: "forgetHeartRateStrap"
                visible: strap.address !== ""
                width: parent.width
                height: Math.max(implicitHeight, UiScale.controlPx(56))
                //% "Forget heart rate strap"
                text: qsTr("Forget heart rate strap")
                icon: "ios-trash-outline"
                onClicked: strap.forget()
            }

            RowSeparator {}

            CompactListItem {
                objectName: "phoneSyncLink"
                width: parent.width
                height: Math.max(UiScale.controlPx(64), implicitHeight)
                iconName: "ios-sync"
                title: qsTr("Phone sync")
                onClicked: app.openPage("phonesync")
            }

            PowerManagementLinkRow {
                width: parent.width
                section: "bluetooth"
                //% "Schedule Bluetooth off"
                title: qsTr("Schedule Bluetooth off")
                //% "Battery"
                subtitle: qsTr("Battery")
            }

            Item { width: 1; height: Dims.h(14) }
        }
    }

    PageTitle {
        //% "Bluetooth"
        text: qsTr("Bluetooth")
    }
}
