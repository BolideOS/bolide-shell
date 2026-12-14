/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceSourceNotifications.qml: the arrival time of every notification
 * still in the list, for the Notifications glance (which counts today's).
 * The glance list loads it only once the list has been shown, and the times
 * are rebuilt only when the notification list changes or the list is shown
 * again; there is no timer and no polling.
 *
 * patch = { state: "ready", times: [ms or null] }
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.nemomobile.lipstick 0.1

Item {
    id: root

    property var patch: ({ "state": "ready", "times": [] })

    function rebuild() {
        var times = []
        for (var i = 0; i < model.itemCount; i++) {
            var notification = model.get(i)
            if (!notification)
                continue
            var stamp = notification.timestamp
                ? new Date(notification.timestamp).getTime() : NaN
            times.push(isNaN(stamp) ? null : stamp)
        }
        patch = { "state": "ready", "times": times }
    }

    function refresh() {
        rebuild()
    }

    NotificationListModel {
        id: model
    }

    Connections {
        target: model
        function onItemCountChanged() { root.rebuild() }
    }

    Component.onCompleted: rebuild()
}
