/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * TrainingDetail.qml: controller of the Training Status detail
 * (GLANCE_DETAILS.md). Created by GlanceDetailPage only when the page is
 * opened. It reads the record Fitness published for the "training-status"
 * glance (once, and again when the registry announces a change), so there is
 * no timer and no computation here: the numbers are Fitness's,
 * DetailsTraining.js lays them out. The pages run vertically: load focus
 * (the next workout), VO2 max of the week, 7 day load, recovery time.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import Nemo.Configuration 1.0
import "DetailsTraining.js" as Training

Item {
    id: root

    // The pager contract (see GlanceDetailPage.qml).
    readonly property var pages: Training.build({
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
        glanceId: "training-status"
    }

    ConfigurationValue {
        id: use12h
        key: "/org/bolideos/settings/use-12h-format"
        defaultValue: false
    }
}
