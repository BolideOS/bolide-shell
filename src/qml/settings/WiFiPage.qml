/*
 * Copyright (C) 2023 - Arseniy Movshev <dodoradio@outlook.com>
 *               2017-2022 - Chupligin Sergey <neochapay@gmail.com>
 *               2021 - Darrel Griët <idanlcontact@gmail.com>
 *               2016 - Sylvia van Os <iamsylvie@openmailbox.org>
 *               2015 - Florent Revest <revestflo@gmail.com>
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

/* A large proportion of this code has been referenced from Nemomobile-UX Glacier-Settings, published at https://github.com/nemomobile-ux/glacier-settings/blob/master/src/plugins/wifi/WifiSettings.qml
 *
 * Ported to the Qt 5 bolide-shell. The radio is switched through powerd
 * (RadioControl) because the Wi-Fi stack only exists while it is requested.
 */

import QtQuick 2.9
import Connman 0.2
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import org.bolide.settings 1.0

Item {
    id: root
    property var pop

    readonly property real sideMargin: Dims.w(12)
    readonly property int rowHeight: UiScale.controlPx(60)

    RadioControl {
        id: radio
        radio: "wifi"
    }

    TechnologyModel {
        id: wifiModel
        name: "wifi"
        onPoweredChanged: {
            root.emptyRescans = 0
            if (powered)
                requestScan()
        }
    }

    // Registered before any dialog opens so Connman's password request always
    // has somewhere to go; the connection dialog listens to it.
    UserAgent {
        id: userAgent
    }

    readonly property string statusText: {
        if (!radio.requested) {
            //% "Wi-Fi is off"
            return radio.lastError !== "" ? radio.lastError : qsTr("Wi-Fi is off")
        }
        if (radio.starting || !wifiModel.powered) {
            //% "Starting Wi-Fi…"
            return qsTr("Starting Wi-Fi…")
        }
        if (wifiModel.scanning) {
            //% "Scanning…"
            return qsTr("Scanning…")
        }
        if (wifiModel.connected) {
            //% "Connected"
            return qsTr("Connected")
        }
        //% "Wi-Fi is on"
        return qsTr("Wi-Fi is on")
    }

    Component.onCompleted: {
        if (wifiModel.powered)
            wifiModel.requestScan()
    }

    // A scan that races wlan bring-up can come back empty; retry a few times
    // while the page is open instead of leaving the list blank.
    property int emptyRescans: 0
    Timer {
        interval: 4000
        repeat: true
        running: root.visible && wifiModel.powered && !wifiModel.scanning
                 && list.count === 0 && root.emptyRescans < 5
        onTriggered: {
            root.emptyRescans++
            wifiModel.requestScan()
        }
    }

    function openNetwork(service, connect) {
        layerStack.push(connectionDialog, {
            servicePath: service.path,
            agent: userAgent,
            connectOnOpen: connect
        })
    }

    ListView {
        id: list
        anchors.fill: parent
        model: wifiModel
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
                //% "Wi-Fi"
                text: qsTr("Wi-Fi")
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

            Item { width: 1; height: Dims.h(2) }
        }

        delegate: Item {
            id: row
            width: list.width
            height: root.rowHeight

            readonly property var service: networkService
            readonly property bool open: service.securityType === 1
            readonly property string subtitle: {
                if (service.connected) {
                    return qsTr("Connected")
                }
                if (service.connecting) {
                    return qsTr("Connecting…")
                }
                if (service.favorite || service.saved) {
                    //% "Saved"
                    return qsTr("Saved")
                }
                return Math.round(service.strength) + "%"
            }

            Rectangle {
                anchors.fill: parent
                color: area.pressed ? Theme.menuHighlightColor : "transparent"
            }

            Icon {
                id: signalIcon
                anchors {
                    left: parent.left
                    leftMargin: root.sideMargin
                    verticalCenter: parent.verticalCenter
                }
                width: UiScale.controlPx(30)
                height: width
                name: row.service.connected ? "ios-wifi" : "ios-wifi-outline"
                color: row.service.connected ? Theme.iconActive : Theme.iconInactive
            }

            Column {
                anchors {
                    left: signalIcon.right
                    leftMargin: Dims.w(3)
                    right: lockIcon.left
                    rightMargin: Dims.w(2)
                    verticalCenter: parent.verticalCenter
                }

                AdaptiveLabel {
                    width: parent.width
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: Theme.textPrimary
                    font.pixelSize: UiScale.textPx(Dims.l(5))
                    //% "Hidden network"
                    text: row.service.name !== "" ? row.service.name : qsTr("Hidden network")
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

            Icon {
                id: lockIcon
                anchors {
                    right: parent.right
                    rightMargin: root.sideMargin
                    verticalCenter: parent.verticalCenter
                }
                width: row.open ? 0 : UiScale.controlPx(24)
                height: width
                visible: !row.open
                name: "ios-lock-outline"
                color: Theme.iconInactive
            }

            MouseArea {
                id: area
                anchors.fill: parent
                onClicked: root.openNetwork(row.service, !row.service.connected)
                onPressAndHold: root.openNetwork(row.service, false)
            }
        }

        footer: Column {
            width: list.width

            AdaptiveLabel {
                visible: wifiModel.powered && list.count === 0 && !wifiModel.scanning
                         && root.emptyRescans >= 5
                x: root.sideMargin
                width: parent.width - 2 * root.sideMargin
                horizontalAlignment: Text.AlignHCenter
                color: Theme.textSecondary
                font.pixelSize: UiScale.textPx(Dims.l(4))
                //% "No networks found"
                text: qsTr("No networks found")
            }

            AdaptiveActionButton {
                visible: wifiModel.powered
                width: parent.width
                height: Math.max(implicitHeight, UiScale.controlPx(56))
                //% "Scan again"
                text: qsTr("Scan again")
                icon: "ios-refresh"
                onClicked: {
                    root.emptyRescans = 0
                    wifiModel.requestScan()
                }
            }

            RowSeparator {}

            PowerManagementLinkRow {
                width: parent.width
                section: "wifi"
                //% "Schedule Wi-Fi off"
                title: qsTr("Schedule Wi-Fi off")
                //% "Power management"
                subtitle: qsTr("Power management")
            }

            Item { width: 1; height: Dims.h(14) }
        }
    }

    PageTitle {
        //% "Wi-Fi"
        text: qsTr("Wi-Fi")
    }

    Component {
        id: connectionDialog
        WiFiConnectionDialog {}
    }
}
