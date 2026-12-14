/*
 * Copyright (C) 2026 BolideOS Contributors
 * All rights reserved.
 *
 * DetailBars.qml: body kind "bars"
 *   { items: [{label, value, color, text}], max, goal, showValues }
 * A column chart: one bar per item (steps in the last 12 hours, steps per
 * day this week, distance, active calories). `max` fixes the top of the
 * scale (else the largest value), `goal` draws a goal line, and
 * `showValues` writes each item's `text` above its bar. A zero value still
 * draws a hairline bar so the slot is visible. Rectangles only.
 *
 * BSD License — see project root for full text.
 */

import QtQuick 2.12
import org.asteroid.controls 1.0
import org.bolide.glances 1.0

Item {
    id: root
    property var spec: ({})
    property color accent: GlanceStyle.textPrimary

    readonly property var items: spec.items || []
    readonly property real slot: width / Math.max(1, items.length)
    readonly property real valueBlock:
        spec.showValues ? GlanceStyle.detailSmallSize + GlanceStyle.lineSpacing
                        : 0
    readonly property real labelBlock:
        GlanceStyle.detailSmallSize + GlanceStyle.detailGap
    readonly property real plotHeight:
        Math.max(0, height - labelBlock - valueBlock)
    readonly property real topValue: {
        if (spec.max > 0)
            return spec.max
        var best = 0
        for (var i = 0; i < items.length; i++)
            best = Math.max(best, items[i].value || 0)
        return Math.max(best, spec.goal || 0, 1)
    }

    function barHeight(value) {
        var v = Math.max(0, value || 0)
        return Math.max(GlanceStyle.chartBarMin,
                        Math.min(1, v / topValue) * plotHeight)
    }

    Rectangle {
        objectName: "detailGoalLine"
        visible: root.spec.goal > 0
        x: 0
        width: root.width
        height: GlanceStyle.separatorHeight
        y: root.valueBlock + root.plotHeight
           - Math.min(1, (root.spec.goal || 0) / root.topValue)
             * root.plotHeight
        color: GlanceStyle.textSecondary
    }

    Repeater {
        model: root.items

        Item {
            objectName: "detailBar"
            x: index * root.slot
            width: root.slot
            height: root.height

            Rectangle {
                id: bar
                width: Math.max(GlanceStyle.chartBarMin,
                                root.slot - GlanceStyle.chartBarGap)
                height: root.barHeight(modelData.value)
                x: (parent.width - width) / 2
                y: root.valueBlock + root.plotHeight - height
                radius: Math.min(width, GlanceStyle.chartBarGap)
                color: modelData.color ? GlanceStyle.resolve(modelData.color)
                                       : root.accent
            }

            Label {
                visible: root.spec.showValues && !!modelData.text
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: bar.top
                anchors.bottomMargin: GlanceStyle.lineSpacing
                text: modelData.text || ""
                font: GlanceStyle.detailRowFont
                color: GlanceStyle.textPrimary
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.valueBlock + root.plotHeight + GlanceStyle.detailGap
                text: modelData.label || ""
                font: GlanceStyle.detailRowFont
                color: GlanceStyle.textSecondary
            }
        }
    }
}
