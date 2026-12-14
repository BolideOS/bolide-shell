/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * CaloriesDetail.qml: controller of the Calories detail
 * (GLANCE_DETAILS.md). Created by GlanceDetailPage only when the page is
 * opened. It reads the record Fitness published for the "calories" glance
 * (once, and again when the registry announces a change), so there is no
 * timer and no computation here: the numbers are Fitness's,
 * DetailsCalories.js lays them out.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import "DetailsCalories.js" as Calories

Item {
    id: root

    // The pager contract (see GlanceDetailPage.qml).
    readonly property var pages: Calories.build({
        "nowMs": nowMs,
        "detail": source.detail
    })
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

    DetailRecordSource {
        id: source
        glanceId: "calories"
    }
}
