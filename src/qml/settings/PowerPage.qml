/*
 * Copyright (C) 2023 - Timo Könnecke <github.com/eLtMosen>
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
import Nemo.DBus 2.0

Item {

    property int pendingIndex: -1

    ListModel {
        id: powerModel
        //% "Power Off"
        ListElement { text: qsTr("Power off"); icon: "ios-power-outline" }
        //% "Reboot"
        ListElement { text: qsTr("Reboot"); icon: "ios-sync" }
        //% "Reboot to bootloader"
        ListElement { text: qsTr("Reboot to bootloader"); icon: "ios-bootloader-outline" }

    }

    SnapListView {
        id: powerItems
        model: powerModel
        anchors {
            fill: parent
            topMargin: Dims.h(15)
            leftMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            rightMargin: DeviceSpecs.hasRoundScreen ? Dims.w(7) : Dims.w(2)
            bottomMargin: DeviceSpecs.hasRoundScreen ? Dims.h(6) : Dims.h(3)
        }
        itemHeight: UiScale.controlPx(Dims.h(17))

        delegate: CompactListItem {
            title: model.text
            iconName: model.icon
            highlight: ListView.isCurrentItem
            width: powerItems.width
            height: Math.max(powerItems.itemHeight, implicitHeight)
            onClicked: {
                pendingIndex = index
                remorse.action = model.text
                remorse.start()
            }
        }
    }

    RemorseTimer {
        id: remorse
        duration: 3000
        //% "Tap to cancel"
        cancelText: qsTr("Tap To Cancel")
        onTriggered: login1DBus.command(pendingIndex)
    }

    DBusInterface {
        id: login1DBus
        bus: DBus.SystemBus
        service: "org.freedesktop.login1"
        path: "/org/freedesktop/login1"
        iface: "org.freedesktop.login1.Manager"
        function command(num) {
            console.error("Power page, chosen item:", num);
            switch(num) {
                case 0:
                    call("PowerOff",[false]);
                    break;
                case 1:
                    call("SetRebootParameter", [""])
                    call("Reboot",[false]);
                    break;
                case 2:
                    call("SetRebootParameter", ["bootloader"])
                    call("Reboot",[false]);
                    break;
                default:
                    console.log("Error: bad case ", num, " in login1DBus command");
            }
        }
    }

    PageTitle {
        text: qsTr("Power")
    }
}
