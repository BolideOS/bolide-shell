/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * Vo2Detail.qml: controller of the VO2 Max detail (GLANCE_DETAILS.md).
 * Created by GlanceDetailPage only when the page is opened. It reads the
 * record Fitness published for the "vo2max" glance (once, and again when the
 * registry announces a change), so there is no timer and no computation
 * here: the numbers are Fitness's, DetailsVo2.js lays them out. The pages
 * run sideways: swipe left for the predictions and the last hikes.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0
import "DetailsVo2.js" as Vo2

Item {
    id: root

    // The pager contract (see GlanceDetailPage.qml).
    readonly property var pages: Vo2.build({
        "nowMs": nowMs,
        "use12h": !!use12h.value,
        "miles": !!useFahrenheit.value,
        "detail": source.detail
    })
    readonly property int revision: 0
    readonly property bool horizontal: true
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
        glanceId: "vo2max"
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
