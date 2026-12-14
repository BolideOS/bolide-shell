/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * GlanceSpark.qml: the small history graph at the right of a glance row (the
 * last 12 hours of heart rate, GLANCE_DETAILS.md). One thin column per slot,
 * its height following the value between `min` and `max`; a slot that is 0
 * (no reading) is left empty. Rectangles only, no timers, no animation, and
 * every size comes from GlanceStyle.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.bolide.glances 1.0

Item {
    id: root

    // { values: [number], min, max, color } or null; the card model's `spark`.
    property var spec: null
    property color color: GlanceStyle.textPrimary

    readonly property var values: spec && spec.values ? spec.values : []
    readonly property real low: spec && spec.min !== undefined ? spec.min : 0
    readonly property real high: spec && spec.max !== undefined
                                 ? Math.max(spec.max, low + 1) : low + 1
    readonly property real slot: width / Math.max(1, values.length)

    implicitHeight: GlanceStyle.sparkHeight

    function columnHeight(value) {
        var share = Math.max(0, Math.min(1, (value - low) / (high - low)))
        return GlanceStyle.sparkBase + share * (height - GlanceStyle.sparkBase)
    }

    Repeater {
        model: root.values

        Rectangle {
            objectName: "glanceSparkColumn"
            visible: modelData > 0
            x: index * root.slot
            width: Math.max(1, root.slot - GlanceStyle.sparkGap)
            height: visible ? root.columnHeight(modelData) : 0
            y: root.height - height
            color: root.color
        }
    }
}
