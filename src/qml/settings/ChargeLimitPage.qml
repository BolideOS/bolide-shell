/*
 * Copyright (C) 2024 - AsteroidOS Contributors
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
 */

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0
import Nemo.DBus 2.0

// Battery protection: stop charging at a chosen level. 100% means no limit.
Item {
    id: root

    property int currentLimit: 100
    property int pendingLimit: 0
    property string fault: ""

    ListModel {
        id: limitModel
        //% "Charge to full"
        ListElement { limit: 100; label: "100%"; note: qsTr("Charge to full") }
        //% "Slightly gentler on the battery"
        ListElement { limit: 95; label: "95%"; note: qsTr("Slightly gentler on the battery") }
        //% "Balanced for daily wear"
        ListElement { limit: 90; label: "90%"; note: qsTr("Balanced for daily wear") }
        //% "Longest battery lifespan"
        ListElement { limit: 85; label: "85%"; note: qsTr("Longest battery lifespan") }
    }

    DBusInterface {
        id: powerd
        bus: DBus.SystemBus
        service: "org.bolideos.powerd"
        path: "/org/bolideos/powerd"
        iface: "org.bolideos.powerd.ProfileManager"
        signalsEnabled: true

        function fail(message) {
            pendingLimit = 0
            fault = message
            loadLimit()
        }

        function loadLimit() {
            typedCall("GetChargeLimitEnabled", [], function(enabled) {
                if (enabled !== true) {
                    currentLimit = 100
                    return
                }
                typedCall("GetChargeLimitPercent", [], function(percent) {
                    currentLimit = Number(percent) || 100
                }, function(error) {
                    fault = qsTr("Charge limit unavailable: %1").arg(error)
                })
            }, function(error) {
                fault = qsTr("Charge limit unavailable: %1").arg(error)
            })
        }

        function applyLimit(limit) {
            if (pendingLimit !== 0)
                return
            pendingLimit = limit
            fault = ""
            if (limit >= 100) {
                typedCall("SetChargeLimitEnabled",
                    [{"type": "b", "value": false}],
                    function(ok) { finish(ok, limit) },
                    function(error) { fail(qsTr("Could not set charge limit: %1").arg(error)) })
                return
            }
            typedCall("SetChargeLimitPercent",
                [{"type": "i", "value": limit}],
                function(ok) {
                    if (ok !== true) {
                        fail(qsTr("Charge limit was not accepted"))
                        return
                    }
                    typedCall("SetChargeLimitEnabled",
                        [{"type": "b", "value": true}],
                        function(enabled) { finish(enabled, limit) },
                        function(error) { fail(qsTr("Could not set charge limit: %1").arg(error)) })
                },
                function(error) { fail(qsTr("Could not set charge limit: %1").arg(error)) })
        }

        function finish(ok, limit) {
            if (ok !== true) {
                fail(qsTr("Charge limit was not accepted"))
                return
            }
            currentLimit = limit
            pendingLimit = 0
            layerStack.pop(root)
        }

        function chargeLimitChanged(enabled, percent) {
            currentLimit = enabled ? Number(percent) : 100
        }

        Component.onCompleted: loadLimit()
    }

    SnapListView {
        id: limitList
        model: limitModel
        anchors {
            fill: parent
            topMargin: Dims.h(15)
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: (faultLabel.visible
                    ? faultLabel.implicitHeight + Dims.h(2) : 0)
                + (DeviceSpecs.hasRoundScreen ? Dims.h(7) : Dims.h(3))
        }
        itemHeight: Math.max(
            UiScale.controlPx(Dims.h(19)),
            UiScale.textPx(Dims.l(5.5))
                + UiScale.textPx(Dims.l(3.8)) * 2 + Dims.h(5))

        delegate: CompactListItem {
            title: model.label
            subtitle: model.note
            iconName: model.limit === 100
                ? "ios-battery-full" : "ios-battery-charging"
            highlight: model.limit === currentLimit
            width: limitList.width
            height: Math.max(limitList.itemHeight, implicitHeight)
            onClicked: powerd.applyLimit(model.limit)
        }
    }

    AdaptiveLabel {
        id: faultLabel
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(8) : Dims.w(4)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(8) : Dims.w(4)
            bottomMargin: DeviceSpecs.hasRoundScreen ? Dims.h(7) : Dims.h(3)
        }
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        visible: fault !== ""
        text: fault
        color: Theme.healthBad
        font.pixelSize: UiScale.textPx(Dims.l(4))
        font.family: UiScale.fontFamily || Theme.fontFamily
    }

    PageTitle {
        //% "Charge limit"
        text: qsTr("Charge limit")
    }
}
