/*
 * Copyright (C) 2023 - Arseniy Movshev <dodoradio@outlook.com>
 *               2022 - Ed Beroset <github.com/beroset>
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
 * Ported to the Qt 5 bolide-shell. The Connman user agent is owned by
 * WiFiPage so it is registered before this dialog starts a connection; this
 * dialog starts the connection itself once it exists, so the password prompt
 * cannot be missed.
 */

import QtQuick 2.9
import Connman 0.2
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import org.bolide.ui 1.0 as Ui

Item {
    id: root
    property var pop
    // UserAgent owned by WiFiPage.
    property var agent: null
    property string servicePath: ""
    property bool connectOnOpen: false
    property string errorText: ""
    // The field that is typed on the keyboard.
    property int editing: -1

    readonly property real sideMargin: Dims.w(12)
    readonly property bool inputRequested: fieldsModel.count > 0
    readonly property bool busy: service.connecting && !root.inputRequested
    readonly property string displayName: service.name !== ""
        ? service.name : qsTr("Hidden network")

    NetworkService {
        id: service
        path: root.servicePath
    }

    ListModel {
        id: fieldsModel
        onCountChanged: {
            if (count === 0)
                keyboard.active = false
        }
    }

    function fieldLabel(name) {
        switch (name) {
        //% "Network name"
        case "Name": return qsTr("Network name")
        //% "Identity"
        case "Identity": return qsTr("Identity")
        //% "Password"
        case "Passphrase": return qsTr("Password")
        //% "Username"
        case "Username": return qsTr("Username")
        //% "Password"
        case "Password": return qsTr("Password")
        }
        return name
    }

    function loadFields(fields) {
        fieldsModel.clear()
        var previous = fields["PreviousPassphrase"]
            ? fields["PreviousPassphrase"]["Value"] : ""
        for (var name in fields) {
            var requirement = fields[name]["Requirement"]
            if (requirement === "informational"
                    || name === "PreviousPassphrase"
                    || name === "WPS" || name === "SSID")
                continue
            fieldsModel.append({
                fieldName: name,
                value: name === "Passphrase" && previous ? previous : ""
            })
        }
        if (fieldsModel.count === 0)
            return
        root.errorText = ""
        // Nothing else can be done than to type the password.
        if (fieldsModel.count === 1)
            root.edit(0)
    }

    function edit(index) {
        root.editing = index
        keyboard.active = true
        keyboard.item.begin(fieldsModel.get(index).value)
    }

    function typed(text) {
        fieldsModel.setProperty(root.editing, "value", text)
        keyboard.active = false
        if (fieldsModel.count === 1)
            root.submit()
    }

    function startConnect() {
        root.errorText = ""
        fieldsModel.clear()
        service.requestConnect()
    }

    function submit() {
        var reply = {}
        for (var i = 0; i < fieldsModel.count; ++i) {
            var field = fieldsModel.get(i)
            if (field.value !== "")
                reply[field.fieldName] = field.value
        }
        if (Object.keys(reply).length === 0) {
            //% "Enter the password first"
            root.errorText = qsTr("Enter the password first")
            return
        }
        root.errorText = ""
        if (root.agent)
            root.agent.sendUserReply(reply)
        fieldsModel.clear()
    }

    function leave() {
        if (root.pop)
            root.pop()
    }

    Component.onCompleted: {
        if (root.connectOnOpen && !service.connected && !service.connecting)
            root.startConnect()
    }

    // A pending password prompt must be answered (cancelled) when the dialog
    // goes away, otherwise Connman keeps the connection attempt waiting.
    Component.onDestruction: {
        if (root.agent && fieldsModel.count > 0)
            root.agent.sendUserReply({})
    }

    Connections {
        target: root.agent
        function onUserInputRequested(requestPath, fields) {
            if (requestPath === root.servicePath)
                root.loadFields(fields)
        }
        function onUserInputCanceled() {
            fieldsModel.clear()
        }
        function onErrorReported(requestPath, message) {
            if (requestPath === root.servicePath)
                root.errorText = message
        }
    }

    Connections {
        target: service
        function onConnectRequestFailed() {
            fieldsModel.clear()
            if (root.errorText === "") {
                //% "Could not connect"
                root.errorText = service.lastConnectError !== ""
                    ? service.lastConnectError : qsTr("Could not connect")
            }
        }
        function onConnectedChanged() {
            if (service.connected) {
                fieldsModel.clear()
                root.errorText = ""
            }
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: content.height + Dims.h(14)
        boundsBehavior: Flickable.DragOverBounds
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: content
            width: parent.width

            Item { width: 1; height: UiScale.controlPx(60) }

            AdaptiveLabel {
                visible: service.connected
                x: root.sideMargin
                width: parent.width - 2 * root.sideMargin
                horizontalAlignment: Text.AlignHCenter
                color: Theme.textSecondary
                font.pixelSize: UiScale.textPx(Dims.l(4))
                //% "IP address"
                text: qsTr("IP address") + ": "
                    + (service.ipv4 && service.ipv4["Address"]
                       ? service.ipv4["Address"] : "—")
            }

            AdaptiveLabel {
                visible: root.busy
                x: root.sideMargin
                width: parent.width - 2 * root.sideMargin
                horizontalAlignment: Text.AlignHCenter
                color: Theme.textSecondary
                font.pixelSize: UiScale.textPx(Dims.l(4))
                //% "Connecting…"
                text: qsTr("Connecting…")
            }

            AdaptiveLabel {
                visible: root.errorText !== ""
                x: root.sideMargin
                width: parent.width - 2 * root.sideMargin
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                color: Theme.textPrimary
                font.pixelSize: UiScale.textPx(Dims.l(4))
                text: root.errorText
            }

            Repeater {
                model: fieldsModel
                delegate: Column {
                    x: root.sideMargin
                    width: content.width - 2 * root.sideMargin
                    spacing: Dims.h(1)

                    AdaptiveLabel {
                        width: parent.width
                        color: Theme.textSecondary
                        font.pixelSize: UiScale.textPx(Dims.l(4))
                        text: root.fieldLabel(model.fieldName)
                    }
                    Rectangle {
                        objectName: "wifiField_" + model.fieldName
                        width: parent.width
                        height: UiScale.controlPx(56)
                        radius: height / 4
                        color: fieldArea.pressed ? Theme.buttonActiveBackground
                                                 : Theme.buttonInactiveBackground

                        Text {
                            anchors {
                                fill: parent
                                leftMargin: Dims.w(3)
                                rightMargin: Dims.w(3)
                            }
                            text: model.value
                            color: Theme.textPrimary
                            font.family: UiScale.fontFamily || "Roboto Condensed"
                            font.pixelSize: UiScale.textPx(Dims.l(5))
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                        MouseArea {
                            id: fieldArea
                            anchors.fill: parent
                            onClicked: root.edit(index)
                        }
                    }
                }
            }

            AdaptiveActionButton {
                visible: root.inputRequested
                width: parent.width
                height: Math.max(implicitHeight, UiScale.controlPx(56))
                //% "Connect"
                text: qsTr("Connect")
                icon: "ios-checkmark-circle-outline"
                onClicked: root.submit()
            }

            AdaptiveActionButton {
                visible: !root.inputRequested && !root.busy && !service.connected
                width: parent.width
                height: Math.max(implicitHeight, UiScale.controlPx(56))
                text: root.errorText !== "" ? qsTr("Try again") : qsTr("Connect")
                icon: "ios-wifi"
                onClicked: root.startConnect()
            }

            AdaptiveActionButton {
                visible: service.connected || root.busy
                width: parent.width
                height: Math.max(implicitHeight, UiScale.controlPx(56))
                //% "Disconnect"
                text: qsTr("Disconnect")
                icon: "ios-close-circle-outline"
                onClicked: {
                    service.requestDisconnect()
                    root.leave()
                }
            }

            AdaptiveLabeledSwitch {
                visible: service.favorite || service.connected
                width: parent.width
                height: Math.max(implicitHeight, UiScale.controlPx(56))
                //% "Autoconnect"
                text: qsTr("Autoconnect")
                checked: service.autoConnect
                onToggled: service.autoConnect = nextChecked
            }

            AdaptiveActionButton {
                visible: service.favorite || service.connected
                width: parent.width
                height: Math.max(implicitHeight, UiScale.controlPx(56))
                background: Theme.buttonInactiveBackground
                //% "Forget network"
                text: qsTr("Forget network")
                icon: "ios-trash-circle"
                onClicked: {
                    service.remove()
                    root.leave()
                }
            }
        }
    }

    PageTitle {
        text: root.displayName
    }

    Loader {
        id: keyboard
        anchors.fill: parent
        active: false
        sourceComponent: Ui.Keyboard {
            readonly property bool only: fieldsModel.count === 1

            mode: "password"
            // A WPA key has 64 characters at most, a user name may be longer.
            maxLength: 250
            placeholder: root.fieldLabel(fieldsModel.get(root.editing).fieldName)
            accent: Theme.textAccent
            doneText: only ? qsTr("Connect") : qsTr("Done")
            canAccept: !only || text !== ""
            onAccepted: root.typed(text)
            onCancelled: keyboard.active = false
        }
    }
}
