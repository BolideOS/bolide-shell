/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * HeartRateDetail.qml: controller of the Heart Rate detail
 * (GLANCE_DETAILS.md). Created by GlanceDetailPage only when the page is
 * opened. It reads the record Fitness published for the "heart-rate" glance
 * (once, and again when the registry announces a change), so there is no
 * timer and no computation here: the numbers are Fitness's,
 * DetailsHeartRate.js lays them out.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0
import "DetailsHeartRate.js" as HeartRate

Item {
    id: root

    // The pager contract (see GlanceDetailPage.qml).
    readonly property var pages: HeartRate.build({
        "nowMs": nowMs,
        "use12h": !!use12h.value,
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
        glanceId: "heart-rate"
    }

    ConfigurationValue {
        id: use12h
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }
}
