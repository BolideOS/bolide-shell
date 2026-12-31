/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * LastActivityDetail.qml: controller of the Last Activity detail
 * (GLANCE_DETAILS.md). Created by GlanceDetailPage only when the page is
 * opened. It reads the record Fitness published for the "recent-activity"
 * glance (once, and again when the registry announces a change), so there is
 * no timer and no computation here: the numbers are Fitness's,
 * DetailsLastActivity.js lays them out.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0
import "DetailsLastActivity.js" as LastActivity

Item {
    id: root

    // The pager contract (see GlanceDetailPage.qml).
    readonly property var context: ({
        "nowMs": nowMs,
        "use12h": !!use12h.value,
        "miles": !!useFahrenheit.value,
        "detail": source.detail
    })
    readonly property var pages: LastActivity.build(context)
    readonly property int revision: 0
    readonly property bool horizontal: false
    readonly property bool showArrows: false
    readonly property int initialIndex: 0
    readonly property var pageAt: null
    readonly property int pageCount: 0

    property real nowMs: Date.now()

    function refresh() {
        nowMs = Date.now()
        source.refresh()
    }

    // Where a tap goes (see GlanceDetailPage.qml).
    function perform(action) {
        if (action === "start")
            return { "page": "workouts" }
        var record = action.indexOf("open:") === 0
            ? LastActivity.recordFor(context, action.slice(5)) : null
        return record ? { "detailKey": "activity", "record": record } : null
    }

    DetailRecordSource {
        id: source
        glanceId: "recent-activity"
    }

    ConfigurationValue {
        id: use12h
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }

    // The unit system follows the temperature setting (Fahrenheit = imperial).
    ConfigurationValue {
        id: useFahrenheit
        key: "/org/bolideos/settings/use-fahrenheit"
        defaultValue: false
    }
}
