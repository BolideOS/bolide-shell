/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceSourceCalendar.qml: today's calendar events for the Calendar glance.
 * The glance list loads it only once the list has been shown (the calendar
 * storage is not opened at shell start), and the list calls refresh() each
 * time it becomes visible so the day window rolls over. Events are collected
 * from the agenda model's own signals; there is no timer and no polling.
 * All-day events are left out: they would fill the whole day line.
 *
 * patch = { state: "ready", events: [{ start, end, title }] } (ms)
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import QtQml 2.2
import Nemo.Configuration 1.0
import org.nemomobile.calendar 1.0

Item {
    id: root

    property var patch: ({ "state": "ready", "events": [] })
    property var today: new Date()
    // The user's clock format, for the event time on the card.
    readonly property bool use12h: !!use12H.value

    ConfigurationValue {
        id: use12H
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }

    // Moves the agenda window to the current day.
    function refresh() {
        today = new Date()
        rebuild()
    }

    function rebuild() {
        var events = []
        for (var i = 0; i < rows.count; i++) {
            var row = rows.objectAt(i)
            // Read the times here and not in the row: a clock time event is
            // another moment after the time zone has changed.
            var start = row && row.occurrence
                ? row.occurrence.startTime.getTime() : 0
            if (start > 0 && !row.allDay) {
                var end = row.occurrence.endTime
                    ? row.occurrence.endTime.getTime() : 0
                events.push({
                    "start": start,
                    "end": end > 0 ? end : start,
                    "title": row.title
                })
            }
        }
        patch = { "state": "ready", "events": events }
    }

    AgendaModel {
        id: agenda
        startDate: new Date(root.today.getFullYear(), root.today.getMonth(),
                            root.today.getDate(), 0, 0, 0)
        endDate: new Date(root.today.getFullYear(), root.today.getMonth(),
                          root.today.getDate(), 23, 59, 59)
    }

    Instantiator {
        id: rows
        model: agenda
        delegate: QtObject {
            readonly property var occurrence: model.occurrence
            readonly property string title:
                model.event ? String(model.event.displayLabel) : ""
            readonly property bool allDay:
                !!(model.event && model.event.allDay)

            onOccurrenceChanged: root.rebuild()
            onTitleChanged: root.rebuild()
        }
        onObjectAdded: root.rebuild()
        onObjectRemoved: root.rebuild()
    }

    Component.onCompleted: rebuild()
}
