/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * TrainingEffectDetail.qml: controller of the Training Effect detail
 * (GLANCE_DETAILS.md). Created by GlanceDetailPage only when the page is
 * opened. It reads the record Fitness published for the "training-effect"
 * glance (once, and again when the registry announces a change); no timer,
 * no computation here. The pages run vertically: aerobic, anaerobic, last
 * workout.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0
import "DetailsTrainingEffect.js" as Effect

Item {
    id: root

    // The pager contract (see GlanceDetailPage.qml).
    readonly property var pages: Effect.build({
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
        glanceId: "training-effect"
    }

    ConfigurationValue {
        id: use12h
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }
}
