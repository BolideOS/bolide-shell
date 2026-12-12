/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceSourceNotifications.qml: counts of the notifications per source app
 * for the Notifications glance. The glance list loads it only once the list
 * has been shown, and the counts are rebuilt only when the notification list
 * changes; there is no timer and no polling.
 *
 * patch = { state: "ready", counts: [{ app, icon, count }] }
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.nemomobile.lipstick 0.1

Item {
    id: root

    property var patch: ({ "state": "ready", "counts": [] })

    function noIcon(text) {
        return text === "" || text === null || text === undefined
    }

    // The notification's own icon wins over its app's icon; an empty string
    // lets the card use the glance's fallback icon.
    function iconOf(notification) {
        if (!noIcon(notification.icon))
            return String(notification.icon)
        if (!noIcon(notification.appIcon))
            return String(notification.appIcon)
        return ""
    }

    function rebuild() {
        var groups = {}
        var order = []
        for (var i = 0; i < model.itemCount; i++) {
            var notification = model.get(i)
            if (!notification)
                continue
            var app = String(notification.appName || notification.summary || "")
            if (!groups[app]) {
                groups[app] = { "app": app, "icon": "", "count": 0 }
                order.push(app)
            }
            groups[app].count++
            if (groups[app].icon === "")
                groups[app].icon = iconOf(notification)
        }
        var counts = []
        for (var j = 0; j < order.length; j++)
            counts.push(groups[order[j]])
        patch = { "state": "ready", "counts": counts }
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
