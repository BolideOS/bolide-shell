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
import Nemo.Configuration 1.0
import org.asteroid.controls 1.0
import org.bolide.theme 1.0
import org.bolide.shellui 1.0

// The same two keys the Calendar app's own mode button and week start read
// and write (bolide-calendar/docs/CALENDAR.md).
Flickable {
    id: root
    contentHeight: contentColumn.implicitHeight + Dims.h(4)

    ConfigurationValue {
        id: viewMode
        objectName: "calendarViewMode"
        key: "/org/bolideos/calendar/view-mode"
        defaultValue: "upnext"
    }

    ConfigurationValue {
        id: weekStart
        objectName: "calendarWeekStart"
        key: "/org/bolideos/calendar/week-start"
        defaultValue: "monday"
    }

    property real rowHeight: UiScale.controlPx(44)

    Column {
        id: contentColumn
        width: parent.width
        spacing: Dims.h(1)

        Item { width: parent.width; height: calendarTitle.height }

        AdaptiveOptionCycler {
            objectName: "calendarModeOption"
            width: parent.width
            height: Math.max(rowHeight, implicitHeight)
            //% "View"
            text: qsTr("View")
            valueArray: ["upnext", "list", "day"]
            displayArray: [
                //% "Up Next"
                qsTr("Up Next"),
                //% "List"
                qsTr("List"),
                //% "Day"
                qsTr("Day")
            ]
            currentValue: viewMode.value
            onValueChanged: viewMode.value = value
        }

        RowSeparator {}

        AdaptiveOptionCycler {
            objectName: "calendarWeekStartOption"
            width: parent.width
            height: Math.max(rowHeight, implicitHeight)
            //% "Week starts on"
            text: qsTr("Week starts on")
            valueArray: ["monday", "sunday"]
            displayArray: [
                //% "Monday"
                qsTr("Monday"),
                //% "Sunday"
                qsTr("Sunday")
            ]
            currentValue: weekStart.value
            onValueChanged: weekStart.value = value
        }
    }

    PageTitle {
        id: calendarTitle
        text: qsTr("Calendar")
    }
}
