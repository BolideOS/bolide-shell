/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceSourceAlarm.qml: the alarms that are switched on, for the Alarm
 * glance. They come from the same AlarmsModel the Alarm app uses (timed's
 * clock alarms); the model is opened only once the glance list has been
 * shown and the Alarm glance is in it. The list calls refresh() each time it
 * becomes visible so the soonest alarm rolls over; changes made in the Alarm
 * app arrive through the model's own signals. There is no timer and no
 * polling, and nothing here reaches the wake path.
 *
 * patch = AlarmGlance.summary() plus { use12h } (see AlarmGlance.js)
 *
 * BSD License - see project root for full text.
 */

import QtQuick 2.12
import QtQml 2.2
import Nemo.Alarms 1.0
import Nemo.Configuration 1.0
import "AlarmGlance.js" as AlarmGlance

Item {
    id: root

    property real nowMs: Date.now()
    property var alarmList: []
    readonly property bool use12h: !!use12H.value

    readonly property var patch: {
        var result = AlarmGlance.summary(nowMs, alarmList)
        result.use12h = use12h
        return result
    }

    function refresh() {
        nowMs = Date.now()
        rebuild()
    }

    function rebuild() {
        var list = []
        for (var i = 0; i < rows.count; i++) {
            var row = rows.objectAt(i)
            if (row) {
                list.push({
                    "hour": row.hour,
                    "minute": row.minute,
                    "enabled": row.enabled,
                    "days": row.days
                })
            }
        }
        alarmList = list
    }

    ConfigurationValue {
        id: use12H
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }

    AlarmsModel {
        id: alarms
    }

    Instantiator {
        id: rows
        model: alarms
        delegate: QtObject {
            readonly property int hour: model.hour
            readonly property int minute: model.minute
            readonly property bool enabled: !!model.enabled
            readonly property string days: String(model.daysOfWeek || "")

            onHourChanged: root.rebuild()
            onMinuteChanged: root.rebuild()
            onEnabledChanged: root.rebuild()
            onDaysChanged: root.rebuild()
        }
        onObjectAdded: root.rebuild()
        onObjectRemoved: root.rebuild()
    }

    Component.onCompleted: rebuild()
}
