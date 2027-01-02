/*
 * Copyright (C) 2017 - Florent Revest <revestflo@gmail.com>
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
import QtQuick.Layouts 1.3
import Nemo.Configuration 1.0
import org.asteroid.controls 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

Flickable {
    id: root
    contentHeight: contentColumn.implicitHeight + Dims.h(4)

    ConfigurationValue {
        id: use12H
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }

    ConfigurationValue {
        id: useFahrenheit
        key: "/org/bolideos/settings/use-fahrenheit"
        defaultValue: false
    }

    property real rowHeight: UiScale.controlPx(44)

    Column {
        id: contentColumn
        width: parent.width
        spacing: Dims.h(1)

        Item { width: parent.width; height: unitsTitle.height }

        AdaptiveLabeledSwitch {
            width: parent.width
            height: Math.max(rowHeight, implicitHeight)
            //% "Use 12H format:"
            text: qsTr("12-hour format")
            checked: use12H.value
            onToggled: {
                if (use12H.value !== nextChecked)
                    use12H.value = nextChecked
            }
        }

        AdaptiveLabeledSwitch {
            width: parent.width
            height: Math.max(rowHeight, implicitHeight)
            //% "Use Fahrenheit:"
            text: qsTr("Fahrenheit")
            checked: useFahrenheit.value
            onToggled: {
                if (useFahrenheit.value !== nextChecked)
                    useFahrenheit.value = nextChecked
            }
        }
    }

    PageTitle {
        id: unitsTitle
        text: qsTr("Units")
    }
}
