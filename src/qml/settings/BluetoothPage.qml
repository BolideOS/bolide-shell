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

import QtQuick 2.9
import org.asteroid.controls 1.0
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

Item {
    id: root
    BluetoothStatus { id: btStatus }

    MouseArea {
        anchors.fill: parent
        onClicked: btStatus.powered = !btStatus.powered
    }

    Column {
        anchors {
            horizontalCenter: parent.horizontalCenter
            verticalCenter: parent.verticalCenter
        }
        width: parent.width * 0.84
        spacing: Dims.h(4)

        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            width: UiScale.controlPx(72)
            height: width
            name: btStatus.powered
                ? "ios-bluetooth-outline"
                : "ios-bluetooth-off-outline"
            color: btStatus.powered
                ? Theme.iconActive : Theme.iconInactive
        }

        AdaptiveLabel {
            width: parent.width
            text: btStatus.powered
                ? qsTr("Bluetooth On")
                : qsTr("Bluetooth Off")
            color: Theme.textPrimary
            font.pixelSize: UiScale.textPx(Dims.l(7))
            font.family: Theme.fontFamily
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

        AdaptiveLabel {
            width: parent.width
            text: btStatus.connected
                ? qsTr("Connected")
                : qsTr("Disconnected")
            color: Theme.textSecondary
            font.pixelSize: UiScale.textPx(Dims.l(5))
            font.family: Theme.fontFamily
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }
    }
}

